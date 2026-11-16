#!/usr/bin/env bash
# factory-env.sh and `chain config`: the developer's .env is found through the link a global
# install makes (or FACTORY_ENV, exclusively); only the two folder keys are read, the environment
# wins, quotes are stripped and ~/ expanded. A global install links this checkout's .env, a
# project install does not, and uninstall.sh removes the link but never the .env.
set -euo pipefail
# start from no settings: the caller (validate.sh) may export FACTORY_ENV or a folder
unset FACTORY_ENV FACTORY_PROJECTS_DIR FACTORY_DOCS_DIR FACTORY_WEB_APP_DIR FACTORY_APP_WORKER_DIR FACTORY_SERVER_APP_DIR FACTORY_WEB_APP_LIBRARY_DIR WEB_APP_DIR APP_WORKER_DIR SERVER_APP_DIR WEB_APP_LIBRARY_DIR

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-factory-env: $*" >&2; exit 1; }
CHAIN="$ROOT/skills/beer_chain/scripts/chain"
H="$TMP/home"; mkdir -p "$H/.claude" "$H/.agents"
config() { env -u FACTORY_ENV -u FACTORY_PROJECTS_DIR -u FACTORY_DOCS_DIR \
  HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" "$@" bash "$CHAIN" config; }
value() { local key="$1"; shift; config "$@" | sed -n "s/^$key=//p"; }

# No .env anywhere: empty values and a hint where the file goes.
grep -q '^# file: none' <<<"$(config)" || fail "missing .env not reported: $(config)"
[ -z "$(value FACTORY_DOCS_DIR)" ] || fail "FACTORY_DOCS_DIR set without a .env"

# Found through ~/.claude/factory.env; only the two folders are read (a model or any other key
# is ignored); quotes stripped; ~/ expanded; a relative folder resolved against the checkout's parent.
cat >"$TMP/dev.env" <<'ENV'
# a comment
FACTORY_DOCS_DIR="~/Product/docs"
FACTORY_PROJECTS_DIR='factory-projects'
CODEX_MODEL=gpt-test
PATH=/hijacked
ENV
ln -s "$TMP/dev.env" "$H/.claude/factory.env"
[ "$(value FACTORY_DOCS_DIR)" = "$H/Product/docs" ] || fail "quotes not stripped or ~/ not expanded: $(value FACTORY_DOCS_DIR)"
[ "$(value FACTORY_PROJECTS_DIR)" = "$(cd "$TMP/.." && pwd)/factory-projects" ] \
  || fail "relative folder not resolved against the checkout's parent: $(value FACTORY_PROJECTS_DIR)"
! grep -qE '^(PATH|CODEX_MODEL)=' <<<"$(config)" || fail "a key other than the two folders was read"
[ "$(env HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" FACTORY_DOCS_DIR=/from-shell bash "$CHAIN" config FACTORY_DOCS_DIR)" = /from-shell ] \
  || fail "the environment must win over the .env"
[ "$(env HOME="$H" CLAUDE_HOME="$H/.claude" AGENTS_HOME="$H/.agents" bash "$CHAIN" config FACTORY_DOCS_DIR)" = "$H/Product/docs" ] || fail "chain config KEY wrong"
rc=0; env HOME="$H" CLAUDE_HOME="$H/.claude" bash "$CHAIN" config CODEX_MODEL >/dev/null 2>&1 || rc=$?
[ "$rc" = 64 ] || fail "a model is no .env setting and should exit 64, got $rc"

# The four upstream checkouts (prototype hub): FACTORY_<X>_DIR resolves like the other folders and is
# exported as <X>_DIR for the host app unless that is already set.
printf 'FACTORY_WEB_APP_DIR=web-app\nFACTORY_APP_WORKER_DIR=/abs/app-worker\nFACTORY_SERVER_APP_DIR=~/srv\nFACTORY_WEB_APP_LIBRARY_DIR=lib\n' >"$TMP/up.env"
[ "$(value FACTORY_WEB_APP_DIR FACTORY_ENV="$TMP/up.env")" = "$(cd "$TMP/.." && pwd)/web-app" ] || fail "FACTORY_WEB_APP_DIR: relative folder not resolved"
[ "$(value FACTORY_APP_WORKER_DIR FACTORY_ENV="$TMP/up.env")" = /abs/app-worker ] || fail "FACTORY_APP_WORKER_DIR not read"
[ "$(value FACTORY_SERVER_APP_DIR FACTORY_ENV="$TMP/up.env")" = "$H/srv" ] || fail "FACTORY_SERVER_APP_DIR: ~/ not expanded"
[ "$(value FACTORY_WEB_APP_LIBRARY_DIR FACTORY_ENV="$TMP/up.env")" = "$(cd "$TMP/.." && pwd)/lib" ] || fail "FACTORY_WEB_APP_LIBRARY_DIR: relative folder not resolved"
[ "$(env -u WEB_APP_LIBRARY_DIR FACTORY_ENV="$TMP/up.env" HOME="$H" bash -c 'source "$1"; load_factory_env; echo "$WEB_APP_LIBRARY_DIR"' _ "$ROOT/skills/beer_chain/scripts/factory-env.sh")" = "$(cd "$TMP/.." && pwd)/lib" ] || fail "load_factory_env must export WEB_APP_LIBRARY_DIR"
[ "$(env -u WEB_APP_DIR -u APP_WORKER_DIR FACTORY_ENV="$TMP/up.env" HOME="$H" bash -c 'source "$1"; load_factory_env; echo "$APP_WORKER_DIR"' _ "$ROOT/skills/beer_chain/scripts/factory-env.sh")" = /abs/app-worker ] \
  || fail "load_factory_env must export APP_WORKER_DIR from FACTORY_APP_WORKER_DIR"
[ "$(env -u WEB_APP_DIR WEB_APP_DIR=/from-shell FACTORY_ENV="$TMP/up.env" HOME="$H" bash -c 'source "$1"; load_factory_env; echo "$WEB_APP_DIR"' _ "$ROOT/skills/beer_chain/scripts/factory-env.sh")" = /from-shell ] \
  || fail "WEB_APP_DIR set in the shell must win over FACTORY_WEB_APP_DIR"

# FACTORY_ENV is exclusive: another file wins, /dev/null means no settings at all.
printf 'FACTORY_DOCS_DIR=/other\n' >"$TMP/other.env"
[ "$(value FACTORY_DOCS_DIR FACTORY_ENV="$TMP/other.env")" = /other ] || fail "FACTORY_ENV file not used"
[ -z "$(value FACTORY_DOCS_DIR FACTORY_ENV=/dev/null)" ] || fail "FACTORY_ENV=/dev/null must disable the linked .env"

# The projects folder: `chain projects` prints FACTORY_PROJECTS_DIR, else specs/ of the repo; the
# record and renderer helpers (bash and Node) write and read the PROJ folders there.
repo="$TMP/repo"; projects="$TMP/projects"; mkdir -p "$repo" "$projects/PROJ-7-demo"; git -C "$repo" init -q
git -C "$repo" remote add origin git@gitlab.com:acme-group/web-app.git # a listed repo: uses the projects folder
printf 'FACTORY_PROJECTS_DIR=%s\nFACTORY_PROJECTS_REPOS=web-app server-app\n' "$projects" >"$TMP/projects.env"
[ "$(cd "$repo" && FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" projects)" = "$projects" ] || fail "chain projects ignores FACTORY_PROJECTS_DIR"
[ "$(cd "$repo" && FACTORY_ENV=/dev/null bash "$CHAIN" projects)" = "$(cd "$repo" && pwd -P)/specs" ] \
  || [ "$(cd "$repo" && FACTORY_ENV=/dev/null bash "$CHAIN" projects)" = "$repo/specs" ] || fail "chain projects fallback is not specs/ of the repo"
(cd "$repo" && FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" state init 7 demo >/dev/null) || fail "state init in the projects folder failed"
[ -f "$projects/PROJ-7-demo/state.json" ] || fail "state.sh did not write into FACTORY_PROJECTS_DIR"
[ ! -e "$repo/specs" ] || fail "state.sh wrote into the repo's specs/ despite FACTORY_PROJECTS_DIR"
(cd "$repo" && FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" timeline --all >/dev/null 2>&1) || fail "timeline (Node) did not read the projects folder"

# Which repos use FACTORY_PROJECTS_DIR: the projects checkout itself and the repos listed in
# FACTORY_PROJECTS_REPOS (default: none), by origin repo name on any host, any case;
# every other repo, one without an origin too, keeps specs/; a FACTORY_PROJECTS_DIR from the shell wins.
mkrepo() { local dir="$TMP/$1"; mkdir -p "$dir"; git -C "$dir" init -q; [ -z "${2:-}" ] || git -C "$dir" remote add origin "$2"; }
mkrepo web https://gitlab.com/acme-group/Web-App.git
mkrepo ssh git@gitlab.com:acme-group/server-app.git
mkrepo moved git@gitlab.com:somebody/web-app # same name on another host and without .git: still listed
mkrepo i2 https://gitlab.com/acme-group/other-app.git
mkrepo lab git@gitlab.com:acme-group/frontend-lab.git
mkrepo foreign https://gitlab.com/acme-group/base_app.git
mkrepo noorigin
mkdir -p "$projects/sub"
top() { (cd "$TMP/$1" && git rev-parse --show-toplevel); }
proj_in() { local dir="$1"; shift; (cd "$dir" && env "$@" FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" projects); }
for r in web ssh moved; do [ "$(proj_in "$TMP/$r")" = "$projects" ] || fail "listed repo $r must use FACTORY_PROJECTS_DIR: $(proj_in "$TMP/$r")"; done
for r in i2 lab foreign noorigin; do
  [ "$(proj_in "$TMP/$r")" = "$(top $r)/specs" ] || fail "$r must keep specs/ of its repo: $(proj_in "$TMP/$r")"
done
[ "$(proj_in "$projects/sub")" = "$projects" ] || fail "inside the projects checkout itself the projects folder must be used"
[ "$(proj_in "$TMP/i2" FACTORY_PROJECTS_DIR=/from-shell)" = /from-shell ] || fail "a FACTORY_PROJECTS_DIR from the shell must win in an unlisted repo"
envf() { printf 'FACTORY_PROJECTS_DIR=%s\n%s\n' "$projects" "$1" >"$TMP/case.env"; echo "$TMP/case.env"; }
[ "$(cd "$TMP/i2" && FACTORY_ENV="$(envf 'FACTORY_PROJECTS_REPOS=other-app, base_app')" bash "$CHAIN" projects)" = "$projects" ] || fail "an explicit list (comma and space separated) not honoured"
[ "$(cd "$TMP/web" && FACTORY_ENV="$(envf 'FACTORY_PROJECTS_REPOS=other-app')" bash "$CHAIN" projects)" = "$(top web)/specs" ] || fail "an explicit list replaces the default"
[ "$(cd "$TMP/web" && FACTORY_ENV="$(envf 'FACTORY_PROJECTS_REPOS=')" bash "$CHAIN" projects)" = "$(top web)/specs" ] || fail "an empty list must mean no repo"
[ "$(cd "$TMP/web" && FACTORY_ENV="$(envf 'FACTORY_PROJECTS_REPOS=*')" bash "$CHAIN" projects)" = "$(top web)/specs" ] || fail "a glob in the list must not match"
cfg="$(cd "$TMP/i2" && FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" config FACTORY_PROJECTS_DIR)"
[ "$cfg" = "$projects" ] || fail "chain config must show the configured folder in any repo, got: $cfg"
[ -z "$(cd "$TMP/i2" && FACTORY_ENV=/dev/null bash "$CHAIN" config FACTORY_PROJECTS_REPOS)" ] || fail "the default list must be empty"
mkdir -p "$TMP/i2/specs/PROJ-8-classic"

# chain mode: names the mode of the repo it runs in, with its projects folder and the reason.
# chain workspace init: marks the folder above the factory checkout as a multi-repo workspace.
ws="$TMP/ws"; mkdir -p "$ws/factory"; printf 'FACTORY_PROJECTS_DIR=fp\nFACTORY_DOCS_DIR=docs\nFACTORY_PROJECTS_REPOS=web-app server-app\n' >"$ws/factory/.env"
wsc() { (cd "$TMP/web" && env FACTORY_ENV="$ws/factory/.env" bash "$CHAIN" "$@"); }
wsc workspace init >/dev/null || fail "workspace init failed"
grep -qF 'beer-factory:workspace' "$ws/WORKSPACE.md" && grep -qF '`web-app`' "$ws/WORKSPACE.md" && grep -qF '`fp`' "$ws/WORKSPACE.md" || fail "WORKSPACE.md lacks the marker or the repos"
grep -qF 'WORKSPACE.md' "$ws/AGENTS.md" && grep -qF 'WORKSPACE.md' "$ws/CLAUDE.md" || fail "AGENTS.md/CLAUDE.md pointers missing"
case "$(wsc mode)" in *"workspace: $ws/WORKSPACE.md"*) ;; *) fail "chain mode must name the WORKSPACE.md" ;; esac
printf 'mine\n' >"$ws/AGENTS.md"; wsc workspace init >/dev/null; [ "$(cat "$ws/AGENTS.md")" = mine ] || fail "an existing AGENTS.md must be kept"
printf 'mine\n' >"$ws/WORKSPACE.md"; if wsc workspace init >/dev/null 2>&1; then fail "a foreign WORKSPACE.md must not be replaced without --force"; fi
wsc workspace init --force >/dev/null && grep -qF 'beer-factory:workspace' "$ws/WORKSPACE.md" || fail "--force must replace it"
if (cd "$TMP/web" && FACTORY_ENV=/dev/null bash "$CHAIN" workspace init >/dev/null 2>&1); then fail "workspace init must refuse in single-repo mode"; fi
mode_in() { local dir="$1"; shift; (cd "$dir" && env "$@" bash "$CHAIN" mode); }
case "$(mode_in "$TMP/web" FACTORY_ENV="$TMP/projects.env")" in "mode: multi-repo"*) ;; *) fail "a listed repo must report multi-repo" ;; esac
out="$(mode_in "$TMP/web" FACTORY_ENV="$TMP/projects.env")"; case "$out" in *"projects: $projects"*) ;; *) fail "multi-repo mode must name the projects folder" ;; esac
case "$(mode_in "$TMP/i2" FACTORY_ENV="$TMP/projects.env")" in "mode: single-repo"*) ;; *) fail "an unlisted repo must report single-repo" ;; esac
out="$(mode_in "$TMP/i2" FACTORY_ENV="$TMP/projects.env")"; case "$out" in *"not listed in FACTORY_PROJECTS_REPOS"*) ;; *) fail "single-repo mode must say why" ;; esac
case "$(mode_in "$TMP/web" FACTORY_ENV=/dev/null)" in "mode: single-repo"*) ;; *) fail "without a factory .env every repo is single-repo" ;; esac
case "$(mode_in "$projects/sub" FACTORY_ENV="$TMP/projects.env")" in "mode: multi-repo"*) ;; *) fail "inside the projects checkout the mode is multi-repo" ;; esac
(cd "$TMP/i2" && FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" state init 8 classic >/dev/null) || fail "state init in an unlisted repo failed"
[ -f "$TMP/i2/specs/PROJ-8-classic/state.json" ] || fail "state.sh did not write into the unlisted repo's specs/"
[ ! -e "$projects/PROJ-8-classic" ] || fail "state.sh wrote an unlisted repo's PROJ into the projects folder"
(cd "$TMP/i2" && FACTORY_ENV="$TMP/projects.env" bash "$CHAIN" timeline --all >/dev/null 2>&1) || fail "timeline (Node) failed in an unlisted repo"

# Global install links this checkout's .env; a project install does not; uninstall removes the link only.
inst="$TMP/inst"; mkdir -p "$inst/.claude" "$inst/.agents" "$TMP/project"
CLAUDE_HOME="$inst/.claude" bash "$ROOT/scripts/install-claude.sh" >/dev/null 2>"$TMP/err"
[ "$(readlink "$inst/.claude/factory.env")" = "$ROOT/.env" ] || fail "global install did not link $ROOT/.env"
if [ ! -f "$ROOT/.env" ]; then grep -q 'copy .env.example to .env' "$TMP/err" || fail "missing .env not hinted"; fi
bash "$ROOT/scripts/install-claude.sh" --project "$TMP/project" >/dev/null 2>&1
[ ! -e "$TMP/project/.claude/factory.env" ] && [ ! -L "$TMP/project/.claude/factory.env" ] || fail "project install must not link the .env"
printf 'mine\n' >"$inst/.agents/factory.env"
AGENTS_HOME="$inst/.agents" bash "$ROOT/scripts/install-codex.sh" >/dev/null 2>"$TMP/err"
[ "$(cat "$inst/.agents/factory.env")" = mine ] || fail "a real file at the link path was overwritten"
grep -q 'is a file, not this checkout' "$TMP/err" || fail "a real file at the link path was not reported"
echo y | env HOME="$H" CLAUDE_HOME="$inst/.claude" AGENTS_HOME="$inst/.agents" CODEX_HOME="$TMP/none" \
  bash "$ROOT/scripts/uninstall.sh" >"$TMP/out" 2>"$TMP/err" || fail "uninstall failed: $(cat "$TMP/err")"
[ ! -L "$inst/.claude/factory.env" ] || fail "uninstall left the factory.env link"
[ -f "$inst/.agents/factory.env" ] || fail "uninstall removed a file that is not its link"
grep -q 'removed the factory .env links' "$TMP/out" || fail "link removal not reported: $(cat "$TMP/out")"

echo "test-factory-env: ok"
