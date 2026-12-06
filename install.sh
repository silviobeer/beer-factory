#!/usr/bin/env bash
# Full setup: verify both provider CLIs (Claude, Codex) and the helper toolchain, install both
# skill sets (and the Antigravity set when Antigravity is on the machine: agy on PATH,
# ${ANTIGRAVITY_HOME:-~/.gemini/config} or ~/.gemini/antigravity-cli; it is never installed from
# here), then offer the optional Sonar CLIs. Every missing or outdated prerequisite
# (minimums in requirements.sh) is listed at once, with an offer to install it (the
# exact commands are shown first; anything but "y" declines, including a
# non-interactive stdin). Nothing is copied until all are present.
# The per-provider installers stay usable alone (beerfac_update runs them;
# single-provider machines use them directly).
# Where the skills go: --global (default; asked when you run it in a terminal) or
# --project <dir> (that project only: <dir>/.claude/skills and <dir>/.agents/skills; Antigravity
# reads that same .agents/skills folder, so a project install leaves Antigravity on its global copy).
# A global install first creates the checkout's .env from .env.example when it has none.
# Keep this file bash-3.2-safe so stock macOS reaches the bash hint, not a syntax error.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project_dir="" scope_given=""
while [ $# -gt 0 ]; do
  case "$1" in
    --global) project_dir=""; scope_given=1; shift ;;
    --project)
      [ $# -ge 2 ] || { echo "usage: install.sh [--global | --project <dir>]" >&2; exit 2; }
      project_dir="$2"; scope_given=1; shift 2 ;;
    *) echo "usage: install.sh [--global | --project <dir>]" >&2; exit 2 ;;
  esac
done
if [ -n "$project_dir" ] && [ ! -d "$project_dir" ]; then
  echo "install: project folder not found: $project_dir" >&2; exit 2
fi
# Tool minimums, pinned download versions and the shared prerequisite check live in requirements.sh.
. "$ROOT/scripts/requirements.sh"
START_PATH="$PATH" # the user's own PATH, before this script adds install folders to it
# Where nvm lives, resolved the way nvm's own installer does.
if [ -n "${NVM_DIR:-}" ]; then nvm_dir="$NVM_DIR"
elif [ -n "${XDG_CONFIG_HOME:-}" ]; then nvm_dir="$XDG_CONFIG_HOME/nvm"
else nvm_dir="$HOME/.nvm"
fi
sudo=""
[ "$(id -u)" = 0 ] || sudo="sudo "
pm=""
for t in brew apt-get dnf; do
  if has "$t"; then pm="$t"; break; fi
done

pkg_install() { # pkg_install " pkg...": the package-manager command installing them (empty without one)
  case "$pm" in
    brew) echo "brew install$1" ;;
    apt-get) echo "${sudo}apt-get update && ${sudo}apt-get install -y$1" ;;
    dnf) echo "${sudo}dnf install -y$1" ;;
  esac
}

plan_installs() { # sets $plan (one command per line, dependency order) and $manual (what it cannot install)
  plan="" manual=""
  local pkgs="" node_cmd="" codex_cmd="" nvm_q t

  # Node comes from nvm, never the package manager: distro packages often ship an
  # end-of-life Node, and nvm installs the current LTS per user, without sudo.
  if lacks node; then
    nvm_q="$(printf '%q' "$nvm_dir")"
    if [ -s "$nvm_dir/nvm.sh" ]; then
      node_cmd=". $nvm_q/nvm.sh"
    else
      node_cmd="curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh | bash && . $nvm_q/nvm.sh"
    fi
    node_cmd="$node_cmd && nvm install --lts && nvm alias default 'lts/*'"
  fi

  for t in git jq perl; do
    if lacks "$t"; then pkgs="$pkgs $t"; fi
  done
  # Codex without npm: the Homebrew cask on macOS, OpenAI's standalone installer elsewhere (it puts
  # codex in ~/.local/bin and needs no Node). The same command brings an outdated codex up to date,
  # except that brew then needs "upgrade".
  if lacks codex; then
    if [ "$pm" = brew ] && [ "$(uname -s)" = Darwin ]; then
      if has codex; then codex_cmd="brew upgrade --cask codex"; else codex_cmd="brew install --cask codex"; fi
    else
      codex_cmd="curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh"
    fi
  fi
  if ! has curl; then
    case "$node_cmd$NL$codex_cmd" in *curl*) pkgs="$pkgs curl" ;; *) if lacks claude; then pkgs="$pkgs curl"; fi ;; esac
  fi
  if [ -n "$pkgs" ]; then
    if [ -n "$pm" ]; then plan="$(pkg_install "$pkgs")"; else manual="$manual$pkgs"; fi
  fi

  if [ -n "$node_cmd" ]; then plan="$plan$NL$node_cmd"; fi
  if lacks claude; then plan="$plan${NL}curl -fsSL https://claude.ai/install.sh | bash"; fi
  if [ -n "$codex_cmd" ]; then plan="$plan$NL$codex_cmd"; fi
  # the forge CLI (gh, or glab with FACTORY_FORGE=gitlab) last and on a line of its own: older distributions do not package it (or package one below
  # the minimum), and a failing line stops the plan.
  if lacks "$forge_tool"; then
    if [ -n "$pm" ]; then plan="$plan$NL$(pkg_install " $forge_tool")"; else manual="$manual $forge_tool"; fi
  fi
  if lacks bash; then manual="$manual bash>=4.4"; fi
  plan="${plan#"$NL"}"
}

use_nvm_node() { # put the node nvm just installed first on PATH, so the prerequisite re-check finds it
  local bin
  bin="$(bash -c '. "$1/nvm.sh" >/dev/null 2>&1; nvm which default' _ "$nvm_dir" 2>/dev/null)" || return 0
  if [ -x "$bin" ]; then PATH="$(dirname "$bin"):$PATH"; hash -r; fi
  return 0
}

run_each() { # run_each <lines>: run every line, reporting failures without stopping
  local cmd old_ifs="$IFS"
  IFS="$NL"; set -f
  for cmd in $1; do
    echo "install: running: $cmd" >&2
    bash -c "$cmd" || echo "install: failed: $cmd" >&2
  done
  IFS="$old_ifs"; set +f
}

run_plan() { # runs $plan line by line, stopping at the first failure
  local cmd old_ifs="$IFS"
  IFS="$NL"; set -f
  for cmd in $plan; do
    echo "install: running: $cmd" >&2
    if ! bash -c "$cmd"; then
      echo "install: failed: $cmd" >&2
      break
    fi
    case "$cmd" in *"nvm install --lts"*) use_nvm_node ;; esac
  done
  IFS="$old_ifs"; set +f
  # The Claude and Codex installers put their CLI in ~/.local/bin, which may not be on PATH yet.
  PATH="$HOME/.local/bin:$PATH"
  hash -r
}

check_prereqs
new_forge_tool=""; has "$forge_tool" || new_forge_tool=1
new_clis=""
for t in claude codex; do
  if ! has "$t"; then new_clis="$new_clis $t"; fi # upgrades keep their sign-in
done

if [ -n "$missing" ]; then
  echo "install: missing prerequisites:$missing" >&2
  plan_installs
  if [ -n "$manual" ]; then
    echo "install: cannot install automatically, install manually:$manual" >&2
  fi
  if [ -n "$plan" ]; then
    echo "install: these commands install the rest:" >&2
    show "$plan"
    if ask "Run them now?"; then run_plan; check_prereqs; fi
  fi
fi

if [ -n "$missing" ]; then
  echo "install: missing prerequisites, nothing installed:$missing" >&2
  echo "install: single-provider machine? Run ./scripts/install-claude.sh, ./scripts/install-codex.sh or ./scripts/install-antigravity.sh alone." >&2
  exit 1
fi

# Without a flag, a terminal run asks where the skills go; anything else installs globally.
if [ -z "$scope_given" ] && [ -t 0 ]; then
  printf 'Install the skills globally (~/.claude, ~/.agents, ~/.gemini/config with Antigravity) or into one project folder? [G/p] ' >&2
  answer=""; read -r answer || true
  case "$answer" in
    p|P|project)
      printf 'Project folder [%s]: ' "$PWD" >&2
      read -r project_dir || true
      [ -n "$project_dir" ] || project_dir="$PWD"
      case "$project_dir" in "~"|"~/"*) project_dir="$HOME${project_dir#\~}" ;; esac
      if [ ! -d "$project_dir" ]; then echo "install: project folder not found: $project_dir" >&2; exit 2; fi ;;
  esac
fi
# A global install links the checkout's .env next to the skills: start it from the template
# the first time, never over an existing one. FACTORY_ENV set means that file is used instead.
if [ -z "$project_dir" ] && [ -z "${FACTORY_ENV+set}" ] && [ ! -e "$ROOT/.env" ]; then
  cp "$ROOT/.env.example" "$ROOT/.env"
  echo "install: created $ROOT/.env from .env.example; edit it to set your projects and docs folders" >&2
fi
if [ -n "$project_dir" ]; then
  bash "$ROOT/scripts/install-claude.sh" --project "$project_dir"
  bash "$ROOT/scripts/install-codex.sh" --project "$project_dir"
  echo "install: Antigravity reads the same $project_dir/.agents/skills as Codex, so it uses its global install here (./scripts/install-antigravity.sh); ./scripts/install-antigravity.sh --project <dir> serves a project without Codex skills" >&2
else
  bash "$ROOT/scripts/install-claude.sh"
  bash "$ROOT/scripts/install-codex.sh"
  # Antigravity is optional and never installed from here: its skills only when it is on this machine.
  # Avoid plain ~/.gemini (also used by standalone Gemini CLI): look for agy, Antigravity's config
  # folder (or ANTIGRAVITY_HOME), or ~/.gemini/antigravity-cli.
  ag_home="${ANTIGRAVITY_HOME:-$HOME/.gemini/config}"
  if has agy || [ -d "$ag_home" ] || [ -d "$HOME/.gemini/antigravity-cli" ]; then
    bash "$ROOT/scripts/install-antigravity.sh"
  else
    echo "install: Antigravity not found (no agy, no ~/.gemini/config); to add its skills later: ./scripts/install-antigravity.sh" >&2
  fi
fi

# Sonar CLIs: only projects with sonar-project.properties need them (P0 preflight enforces
# that per project), so they are optional here. Login and SONAR_TOKEN stay manual.
# Their per-user folders count before a new shell picks them up, so a re-run does not
# offer them again.
PATH="$HOME/.local/share/sonarqube-cli/bin:$HOME/.local/bin:$PATH"
hash -r
sonar_plan=""
if ! has sonar; then
  sonar_plan="curl -o- https://raw.githubusercontent.com/SonarSource/sonarqube-cli/refs/heads/master/user-scripts/install.sh | bash"
fi
if ! has sonar-scanner; then
  if [ "$pm" = brew ]; then
    sonar_plan="$sonar_plan${NL}brew install sonar-scanner"
  else
    case "$(uname -s)-$(uname -m)" in
      Linux-x86_64) platform=linux-x64 ;;
      Linux-aarch64|Linux-arm64) platform=linux-aarch64 ;;
      Darwin-x86_64) platform=macosx-x64 ;;
      Darwin-arm64) platform=macosx-aarch64 ;;
      *) platform="" ;;
    esac
    if [ -n "$platform" ]; then
      if ! has unzip && [ -n "$pm" ]; then sonar_plan="$sonar_plan$NL$(pkg_install " unzip")"; fi
      zip="sonar-scanner-cli-$SONAR_SCANNER_VERSION-$platform.zip"
      share="$(printf '%q' "$HOME/.local/share")" bin="$(printf '%q' "$HOME/.local/bin")"
      sonar_plan="$sonar_plan${NL}t=\$(mktemp -d) && curl -fsSL -o \"\$t/$zip\" https://binaries.sonarsource.com/Distribution/sonar-scanner-cli/$zip && unzip -qo \"\$t/$zip\" -d $share && rm -rf \"\$t\" && mkdir -p $bin && ln -sf $share/sonar-scanner-$SONAR_SCANNER_VERSION-$platform/bin/sonar-scanner $bin/sonar-scanner"
    else
      echo "install: no sonar-scanner download for $(uname -s)-$(uname -m); see docs/installation.md (Sonar) to install it by hand" >&2
    fi
  fi
fi
sonar_plan="${sonar_plan#"$NL"}"
if [ -n "$sonar_plan" ]; then
  echo "install: the Sonar CLIs (only for projects with sonar-project.properties) are missing; these commands install them:" >&2
  show "$sonar_plan"
  if ask "Install the Sonar CLIs now?"; then
    run_each "$sonar_plan"
    hash -r
    if has sonar && has sonar-scanner; then
      echo "install: Sonar CLIs installed. By hand: run 'sonar auth login', and put SONAR_TOKEN=... (Sonar: My Account > Security) in your project's control-checkout .env.local" >&2
    else
      echo "install: the Sonar CLIs are not fully installed (see above); only projects with sonar-project.properties need them" >&2
    fi
  fi
fi
sonar_dirs=""
for t in sonar sonar-scanner; do
  if has "$t"; then
    d="$(dirname "$(command -v "$t")")"
    case ":$START_PATH:" in *":$d:"*) ;; *) sonar_dirs="$sonar_dirs $d" ;; esac
  fi
done
if [ -n "$sonar_dirs" ]; then
  echo "install: Sonar CLIs not on your PATH when this ran:$sonar_dirs; open a new terminal, and if they are still missing add export PATH=\"<folder>:\$PATH\" to your shell profile" >&2
fi
if [ -n "$new_forge_tool" ]; then
  echo "install: newly installed: $forge_tool; sign in with: $forge_tool auth login" >&2
fi
if [ -n "$new_clis" ]; then
  echo "install: newly installed:$new_clis; start each once to sign in" >&2
fi
