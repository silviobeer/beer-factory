#!/usr/bin/env bash
# factory-env.sh and `factory config`: the developer's .env is found through the link a global
# install makes (or FACTORY_ENV, exclusively); only the two folder keys are read, the environment
# wins, quotes are stripped and ~/ expanded. A global install links this checkout's .env, a
# project install does not, and uninstall.sh removes the link but never the .env.
set -euo pipefail
# start from no settings: the caller (validate.sh) may export FACTORY_ENV or a folder
unset FACTORY_ENV FACTORY_PROJECTS_DIR FACTORY_DOCS_DIR

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-factory-env: $*" >&2; exit 1; }
FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"
H="$TMP/home"; mkdir -p "$H/.claude" "$H/.agents"
config() { env -u FACTORY_ENV -u FACTORY_PROJECTS_DIR -u FACTORY_DOCS_DIR \
  HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" ANTIGRAVITY_HOME="$H/.gemini/config" "$@" bash "$FACTORY" config; }
value() { local key="$1"; shift; config "$@" | sed -n "s/^$key=//p"; }

# No .env anywhere: empty values and a hint where the file goes.
grep -q '^# file: none' <<<"$(config)" || fail "missing .env not reported: $(config)"
[ -z "$(value FACTORY_DOCS_DIR)" ] || fail "FACTORY_DOCS_DIR set without a .env"
# Another skill factory's factory.env link is never read: only beerfac.env is this factory's.
printf 'FACTORY_DOCS_DIR=/foreign\n' >"$TMP/foreign.env"
ln -s "$TMP/foreign.env" "$H/.claude/factory.env"
[ -z "$(value FACTORY_DOCS_DIR)" ] || fail "another factory's factory.env link was read: $(value FACTORY_DOCS_DIR)"
rm -f "$H/.claude/factory.env"

# Found through ~/.claude/beerfac.env; only the two folders are read (a model or any other key
# is ignored); quotes stripped; ~/ expanded; a relative folder resolved against the checkout's parent.
cat >"$TMP/dev.env" <<'ENV'
# a comment
FACTORY_DOCS_DIR="~/Product/docs"
FACTORY_PROJECTS_DIR='factory-projects'
CODEX_MODEL=gpt-test
PATH=/hijacked
ENV
ln -s "$TMP/dev.env" "$H/.claude/beerfac.env"
[ "$(value FACTORY_DOCS_DIR)" = "$H/Product/docs" ] || fail "quotes not stripped or ~/ not expanded: $(value FACTORY_DOCS_DIR)"
[ "$(value FACTORY_PROJECTS_DIR)" = "$(cd "$TMP/.." && pwd)/factory-projects" ] \
  || fail "relative folder not resolved against the checkout's parent: $(value FACTORY_PROJECTS_DIR)"
! grep -qE '^(PATH|CODEX_MODEL)=' <<<"$(config)" || fail "a key other than the two folders was read"
[ "$(env HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" FACTORY_DOCS_DIR=/from-shell bash "$FACTORY" config FACTORY_DOCS_DIR)" = /from-shell ] \
  || fail "the environment must win over the .env"
[ "$(env HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" bash "$FACTORY" config FACTORY_DOCS_DIR)" = "$H/Product/docs" ] || fail "factory config KEY wrong"
rc=0; env HOME="$H" CLAUDE_HOME="$H/.claude" bash "$FACTORY" config CODEX_MODEL >/dev/null 2>&1 || rc=$?
[ "$rc" = 64 ] || fail "a model is no .env setting and should exit 64, got $rc"

# Skills run from Antigravity's home find the link next to its skills/: ${ANTIGRAVITY_HOME:-~/.gemini/config}/beerfac.env.
ag="$TMP/ag-home"; mkdir -p "$ag/.gemini/config" "$TMP/ag-custom"; printf 'FACTORY_DOCS_DIR=/from-antigravity\n' >"$TMP/ag.env"
agc() { env -u FACTORY_ENV -u FACTORY_PROJECTS_DIR -u FACTORY_DOCS_DIR -u CLAUDE_HOME -u AGENTS_HOME -u ANTIGRAVITY_HOME HOME="$ag" "$@" bash "$FACTORY" config FACTORY_DOCS_DIR; }
[ -z "$(agc)" ] || fail "an empty Antigravity home must give no settings"
ln -s "$TMP/ag.env" "$ag/.gemini/config/beerfac.env"
[ "$(agc)" = /from-antigravity ] || fail "~/.gemini/config/beerfac.env not found: $(agc)"
rm "$ag/.gemini/config/beerfac.env"; ln -s "$TMP/ag.env" "$TMP/ag-custom/beerfac.env"
[ "$(agc ANTIGRAVITY_HOME="$TMP/ag-custom")" = /from-antigravity ] || fail "ANTIGRAVITY_HOME/beerfac.env not found: $(agc ANTIGRAVITY_HOME="$TMP/ag-custom")"

# FACTORY_ENV is exclusive: another file wins, /dev/null means no settings at all.
printf 'FACTORY_DOCS_DIR=/other\n' >"$TMP/other.env"
[ "$(value FACTORY_DOCS_DIR FACTORY_ENV="$TMP/other.env")" = /other ] || fail "FACTORY_ENV file not used"
[ -z "$(value FACTORY_DOCS_DIR FACTORY_ENV=/dev/null)" ] || fail "FACTORY_ENV=/dev/null must disable the linked .env"

# The projects folder: `factory projects` prints FACTORY_PROJECTS_DIR, else specs/ of the repo; the
# record and renderer helpers (bash and Node) write and read the PROJ folders there.
repo="$TMP/repo"; projects="$TMP/projects"; mkdir -p "$repo" "$projects/PROJ-7-demo"; git -C "$repo" init -q
printf 'FACTORY_PROJECTS_DIR=%s\n' "$projects" >"$TMP/projects.env"
[ "$(cd "$repo" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" projects)" = "$projects" ] || fail "factory projects ignores FACTORY_PROJECTS_DIR"
[ "$(cd "$repo" && FACTORY_ENV=/dev/null bash "$FACTORY" projects)" = "$(cd "$repo" && pwd -P)/specs" ] \
  || [ "$(cd "$repo" && FACTORY_ENV=/dev/null bash "$FACTORY" projects)" = "$repo/specs" ] || fail "factory projects fallback is not specs/ of the repo"
(cd "$repo" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" state init 7 demo >/dev/null) || fail "state init in the projects folder failed"
[ -f "$projects/PROJ-7-demo/state.json" ] || fail "state.sh did not write into FACTORY_PROJECTS_DIR"
[ ! -e "$repo/specs" ] || fail "state.sh wrote into the repo's specs/ despite FACTORY_PROJECTS_DIR"
(cd "$repo" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" timeline --all >/dev/null 2>&1) || fail "timeline (Node) did not read the projects folder"

# A configured FACTORY_PROJECTS_DIR is the projects folder in every repo and folder: whatever the
# origin is called, without an origin, outside any repository, and inside the projects checkout.
# specs/ of the current repo is used only when no folder is configured; the shell wins over the file.
mkrepo() { local dir="$TMP/$1"; mkdir -p "$dir"; git -C "$dir" init -q; [ -z "${2:-}" ] || git -C "$dir" remote add origin "$2"; }
mkrepo web https://gitlab.com/acme-group/Web-App.git
mkrepo factory git@gitlab.com:acme-group/factory.git
mkrepo lab git@gitlab.com:acme-group/frontend-lab.git
mkrepo noorigin
mkdir -p "$projects/sub" "$TMP/plain/deep" "$TMP/factory/skills/beerfac_factory"
top() { (cd "$TMP/$1" && git rev-parse --show-toplevel); }
proj_in() { local dir="$1"; shift; (cd "$dir" && env "$@" FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" projects); }
for d in "$TMP/web" "$TMP/factory" "$TMP/factory/skills/beerfac_factory" "$TMP/lab" "$TMP/noorigin" "$TMP/plain/deep" "$projects/sub"; do
  [ "$(proj_in "$d")" = "$projects" ] || fail "the configured projects folder must be used in $d: $(proj_in "$d")"
done
[ "$(proj_in "$TMP/lab" FACTORY_PROJECTS_DIR=/from-shell)" = /from-shell ] || fail "a FACTORY_PROJECTS_DIR from the shell must win over the file"
[ "$(cd "$TMP/lab" && FACTORY_ENV=/dev/null bash "$FACTORY" projects)" = "$(top lab)/specs" ] || fail "without a configured folder the repo's specs/ is the projects folder"
cfg="$(cd "$TMP/lab" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" config FACTORY_PROJECTS_DIR)"
[ "$cfg" = "$projects" ] || fail "factory config must show the configured folder in any repo, got: $cfg"
# a key of an older .env that is no longer a setting is ignored, not an error
printf 'FACTORY_PROJECTS_DIR=%s\nFACTORY_PROJECTS_REPOS=web-app\n' "$projects" >"$TMP/old.env"
[ "$(cd "$TMP/lab" && FACTORY_ENV="$TMP/old.env" bash "$FACTORY" projects)" = "$projects" ] || fail "an .env with a retired key must still give the projects folder"
rc=0; (cd "$TMP/lab" && FACTORY_ENV="$TMP/old.env" bash "$FACTORY" config FACTORY_PROJECTS_REPOS) >/dev/null 2>&1 || rc=$?
[ "$rc" = 64 ] || fail "a retired setting must be unknown to factory config, got $rc"
mkdir -p "$TMP/lab/specs/PROJ-8-local" "$projects/PROJ-8-shared"
(cd "$TMP/lab" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" state init 8 shared >/dev/null) || fail "state init from another repo failed"
[ -f "$projects/PROJ-8-shared/state.json" ] || fail "the state helper did not write into the configured projects folder"
[ ! -e "$TMP/lab/specs/PROJ-8-local/state.json" ] || fail "the state helper wrote into the repo's own specs/"
[ "$(cd "$TMP/factory/skills/beerfac_factory" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" projects list | awk '$1 == "PROJ-8" { print $2 }')" = shared ] \
  || fail "factory projects list must read the configured folder from any repo"
(cd "$TMP/lab" && FACTORY_ENV="$TMP/projects.env" bash "$FACTORY" timeline --all >/dev/null 2>&1) || fail "timeline (Node) failed from another repo"

# factory mode: names the mode of the repo it runs in, with its projects folder and the reason.
# factory workspace init: marks the folder above the factory checkout as a multi-repo workspace.
ws="$TMP/ws"; mkdir -p "$ws/factory"; printf 'FACTORY_PROJECTS_DIR=fp\nFACTORY_DOCS_DIR=docs\n' >"$ws/factory/.env"
wsc() { (cd "$TMP/web" && env FACTORY_ENV="$ws/factory/.env" bash "$FACTORY" "$@"); }
wsc workspace init >/dev/null || fail "workspace init failed"
grep -qF 'beer-factory:workspace' "$ws/WORKSPACE.md" && grep -qF '`docs`' "$ws/WORKSPACE.md" && grep -qF '`fp`' "$ws/WORKSPACE.md" || fail "WORKSPACE.md lacks the marker or the repos"
grep -qF 'WORKSPACE.md' "$ws/AGENTS.md" && grep -qF 'WORKSPACE.md' "$ws/CLAUDE.md" || fail "AGENTS.md/CLAUDE.md pointers missing"
case "$(wsc mode)" in *"workspace: $ws/WORKSPACE.md"*) ;; *) fail "factory mode must name the WORKSPACE.md" ;; esac
printf 'mine\n' >"$ws/AGENTS.md"; wsc workspace init >/dev/null; [ "$(cat "$ws/AGENTS.md")" = mine ] || fail "an existing AGENTS.md must be kept"
printf 'mine\n' >"$ws/WORKSPACE.md"; if wsc workspace init >/dev/null 2>&1; then fail "a foreign WORKSPACE.md must not be replaced without --force"; fi
wsc workspace init --force >/dev/null && grep -qF 'beer-factory:workspace' "$ws/WORKSPACE.md" || fail "--force must replace it"
if (cd "$TMP/web" && FACTORY_ENV=/dev/null bash "$FACTORY" workspace init >/dev/null 2>&1); then fail "workspace init must refuse in single-repo mode"; fi
mode_in() { local dir="$1"; shift; (cd "$dir" && env "$@" bash "$FACTORY" mode); }
case "$(mode_in "$TMP/web" FACTORY_ENV="$TMP/projects.env")" in "mode: multi-repo"*) ;; *) fail "a configured projects folder must report multi-repo" ;; esac
out="$(mode_in "$TMP/lab" FACTORY_ENV="$TMP/projects.env")"; case "$out" in *"projects: $projects"*) ;; *) fail "multi-repo mode must name the projects folder" ;; esac
case "$(mode_in "$TMP/web" FACTORY_ENV=/dev/null)" in "mode: single-repo"*) ;; *) fail "without a factory .env every repo is single-repo" ;; esac
out="$(mode_in "$TMP/web" FACTORY_ENV=/dev/null)"; case "$out" in *"no factory .env"*) ;; *) fail "single-repo mode must say why" ;; esac
printf 'FACTORY_DOCS_DIR=docs\n' >"$TMP/nodir.env"
out="$(mode_in "$TMP/web" FACTORY_ENV="$TMP/nodir.env")"; case "$out" in *"FACTORY_PROJECTS_DIR is not set"*) ;; *) fail "single-repo mode must name the missing setting" ;; esac
case "$(mode_in "$projects/sub" FACTORY_ENV="$TMP/projects.env")" in "mode: multi-repo"*) ;; *) fail "inside the projects checkout the mode is multi-repo" ;; esac

# FACTORY_WORKSPACE_DIR: the workspace lives apart from the factory checkout. Relative folders resolve against
# it (a relative workspace against the checkout's parent); WORKSPACE.md goes there and names in-workspace
# folders by name, the factory outside it by its full path.
w2="$TMP/w2"; mkdir -p "$w2/factory" "$TMP/products/acme"
printf 'FACTORY_WORKSPACE_DIR=../products/acme\nFACTORY_PROJECTS_DIR=fp\nFACTORY_DOCS_DIR=/abs/docs\n' >"$w2/factory/.env"
w2c() { (cd "$TMP/web" && env -u FACTORY_WORKSPACE_DIR -u FACTORY_PROJECTS_DIR -u FACTORY_DOCS_DIR FACTORY_ENV="$w2/factory/.env" "$@" bash "$FACTORY" "${W2ARGS[@]}"); }
W2ARGS=(config FACTORY_WORKSPACE_DIR); [ "$(w2c)" = "$TMP/products/acme" ] || fail "a relative workspace must resolve against the checkout's parent: $(w2c)"
W2ARGS=(config FACTORY_PROJECTS_DIR); [ "$(w2c)" = "$TMP/products/acme/fp" ] || fail "a relative folder must resolve against the workspace: $(w2c)"
W2ARGS=(config FACTORY_DOCS_DIR); [ "$(w2c)" = /abs/docs ] || fail "an absolute folder must stay as it is"
W2ARGS=(config FACTORY_PROJECTS_DIR); [ "$(w2c FACTORY_WORKSPACE_DIR=/shell/ws)" = /shell/ws/fp ] || fail "a workspace from the shell must win and anchor the folders"
W2ARGS=(workspace init); w2c >/dev/null || fail "workspace init with FACTORY_WORKSPACE_DIR failed"
[ -f "$TMP/products/acme/WORKSPACE.md" ] && [ ! -e "$w2/WORKSPACE.md" ] || fail "WORKSPACE.md must go into FACTORY_WORKSPACE_DIR"
grep -qF '| `fp` |' "$TMP/products/acme/WORKSPACE.md" && grep -qF "| \`$w2/factory\` |" "$TMP/products/acme/WORKSPACE.md" \
  && grep -qF '| `/abs/docs` |' "$TMP/products/acme/WORKSPACE.md" || fail "WORKSPACE.md must name folders inside by name, outside by path"
W2ARGS=(mode); case "$(w2c)" in *"workspace: $TMP/products/acme/WORKSPACE.md"*) ;; *) fail "factory mode must name the WORKSPACE.md in FACTORY_WORKSPACE_DIR" ;; esac
printf 'FACTORY_WORKSPACE_DIR=/no/such/ws\nFACTORY_PROJECTS_DIR=fp\n' >"$w2/factory/.env"
W2ARGS=(workspace init); if w2c >/dev/null 2>&1; then fail "workspace init must refuse a missing workspace folder"; fi

# factory config set/unset: edit one setting in the real .env behind the link (the link stays a link);
# set replaces the active line, else fills a commented-out one, else appends; unset comments it out.
ch="$TMP/cfg-home"; mkdir -p "$ch/.claude" "$TMP/cfg-factory"
printf '# keep me\nFACTORY_PROJECTS_DIR=factory-projects\n# FACTORY_FORGE=github\nFACTORY_DOCS_DIR=docs\nFACTORY_DOCS_DIR=dup\n' >"$TMP/cfg-factory/.env"
ln -s "$TMP/cfg-factory/.env" "$ch/.claude/beerfac.env"
cset() { env -u FACTORY_ENV -u FACTORY_PROJECTS_DIR -u FACTORY_DOCS_DIR -u FACTORY_FORGE \
  HOME="$ch" CLAUDE_HOME="$ch/.claude" AGENTS_HOME="$ch/.agents" bash "$FACTORY" config "$@"; }
cset set FACTORY_FORGE gitlab >/dev/null && cset set FACTORY_DOCS_DIR "/my docs" >/dev/null && cset unset FACTORY_PROJECTS_DIR >/dev/null \
  || fail "config set/unset failed"
[ -L "$ch/.claude/beerfac.env" ] || fail "config set replaced the link instead of the file behind it"
[ "$(cat "$TMP/cfg-factory/.env")" = "$(printf '# keep me\n# FACTORY_PROJECTS_DIR=factory-projects\nFACTORY_FORGE=gitlab\nFACTORY_DOCS_DIR=/my docs')" ] \
  || fail "config set/unset wrote the wrong .env: $(cat "$TMP/cfg-factory/.env")"
[ "$(cset FACTORY_DOCS_DIR)" = "/my docs" ] && [ -z "$(cset FACTORY_PROJECTS_DIR)" ] || fail "the edited settings are not in effect"
cset set FACTORY_PROJECTS_DIR fp >/dev/null; grep -qx 'FACTORY_PROJECTS_DIR=fp' "$TMP/cfg-factory/.env" && ! grep -q '^# FACTORY_PROJECTS_DIR' "$TMP/cfg-factory/.env" \
  || fail "set must fill the commented-out line of an unset key"
for bad in "set BOGUS x" "set FACTORY_FORGE" "unset" "set FACTORY_FORGE a b"; do
  rc=0; cset $bad >/dev/null 2>&1 || rc=$?; [ "$rc" = 64 ] || fail "factory config $bad must exit 64, got $rc"
done
rc=0; env FACTORY_ENV=/dev/null bash "$FACTORY" config set FACTORY_FORGE github >/dev/null 2>&1 || rc=$?
[ "$rc" = 1 ] || fail "config set without a .env must fail, got $rc"

# Global install links this checkout's .env; a project install does not; uninstall removes the link only.
# An older install's factory.env link to this checkout is dropped; another factory's link stays.
inst="$TMP/inst"; mkdir -p "$inst/.claude" "$inst/.agents" "$TMP/project"
ln -s "$ROOT/.env" "$inst/.claude/factory.env"
ln -s "$TMP/foreign.env" "$inst/.agents/factory.env"
CLAUDE_HOME="$inst/.claude" bash "$ROOT/scripts/install-claude.sh" >/dev/null 2>"$TMP/err"
[ ! -L "$inst/.claude/factory.env" ] || fail "install left the older factory.env link to this checkout"
[ "$(readlink "$inst/.claude/beerfac.env")" = "$ROOT/.env" ] || fail "global install did not link $ROOT/.env"
if [ ! -f "$ROOT/.env" ]; then grep -q 'copy .env.example to .env' "$TMP/err" || fail "missing .env not hinted"; fi
bash "$ROOT/scripts/install-claude.sh" --project "$TMP/project" >/dev/null 2>&1
[ ! -e "$TMP/project/.claude/beerfac.env" ] && [ ! -L "$TMP/project/.claude/beerfac.env" ] || fail "project install must not link the .env"
printf 'mine\n' >"$inst/.agents/beerfac.env"
AGENTS_HOME="$inst/.agents" bash "$ROOT/scripts/install-codex.sh" >/dev/null 2>"$TMP/err"
[ "$(cat "$inst/.agents/beerfac.env")" = mine ] || fail "a real file at the link path was overwritten"
grep -q 'is a file, not this checkout' "$TMP/err" || fail "a real file at the link path was not reported"
echo y | env HOME="$H" CLAUDE_HOME="$inst/.claude" AGENTS_HOME="$inst/.agents" CODEX_HOME="$TMP/none" \
  bash "$ROOT/uninstall.sh" >"$TMP/out" 2>"$TMP/err" || fail "uninstall failed: $(cat "$TMP/err")"
[ ! -L "$inst/.claude/beerfac.env" ] || fail "uninstall left the beerfac.env link"
[ -f "$inst/.agents/beerfac.env" ] || fail "uninstall removed a file that is not its link"
[ "$(readlink "$inst/.agents/factory.env")" = "$TMP/foreign.env" ] || fail "install or uninstall touched another factory's factory.env link"
grep -q 'removed the factory .env links' "$TMP/out" || fail "link removal not reported: $(cat "$TMP/out")"

echo "test-factory-env: ok"
