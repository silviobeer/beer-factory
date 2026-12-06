# requirements.sh — the setup's tool requirements, pinned download versions and shared
# helpers, sourced (not run) by install.sh, check-setup.sh and uninstall.sh. Keep this
# file bash-3.2-safe.

# Minimums. When a change needs a newer tool, raise it here: check-setup.sh then flags
# machines still below it after a pull, and install.sh offers the upgrade.
# Empty = any version.
REQ_CLAUDE=
REQ_CODEX=
REQ_GIT=
# The repository host CLI is the one of the forge in use: gh for GitHub (the default), glab for GitLab (FACTORY_FORGE=gitlab).
# 2.40: gh with `pr view --json headRefOid,state` and `api --paginate --jq`, which delivery and cleanup read.
REQ_GH=2.40
# 1.53: the oldest glab checked to have `mr view --output json`, which delivery and cleanup read (Debian 13 packages it).
REQ_GLAB=1.53
case "${FACTORY_FORGE:-github}" in gitlab) forge_tool=glab ;; *) forge_tool=gh ;; esac # the CLI the setup requires
# 1.7: the gates name a jq variable $label, which jq 1.6 rejects as a keyword (Debian 12 and Ubuntu 22.04 ship 1.6).
REQ_JQ=1.7
# Oldest maintained Node.js LTS (22: end of life April 2027) and the version CI runs.
# Raise it when that line reaches end of life. install.sh always installs the current LTS.
REQ_NODE=22
REQ_BASH=4.4

# Versions install.sh downloads when a tool is missing (not checked by check-setup.sh).
NVM_VERSION=v0.40.5
SONAR_SCANNER_VERSION=8.2.0.6438

# Folder names from before every skill got the beerfac_ prefix. An install that still has them would
# list each skill twice, so they count as retired.
UNPREFIXED_SKILLS="0_chain-guide 0a_product-vision 0b_intake 1_concept 1a_clarification 1b_visual-companion 1c_frontend-design 1d_fac_prototyping 1d_prototyping 1e_concept-sync 2_requirements-engineer 2b_handoff-package 2c_review-reconcile 2e_handoff-refinement 3_architecture 4_writing-plans 5_executing 5b_executing-large-model 6_qa 7_documentation 8_delivery bugfixing chain cross-review refactor-dreamer sonar-cli supabase-local-dev update-chain vibecoder"
# Folder names from before the prefix became beerfac_ (the beer_ prefix). An install that still has them
# would list each skill twice, so they count as retired.
BEER_PREFIXED_SKILLS="beer_0a_product-vision beer_0b_intake beer_0c_bootstrap beer_0_chain-guide beer_1a_clarification beer_1b_visual-companion beer_1c_frontend-design beer_1_concept beer_1d_prototyping beer_1e_concept-sync beer_2b_handoff-package beer_2c_review-reconcile beer_2e_handoff-refinement beer_2_requirements-engineer beer_3_architecture beer_4_writing-plans beer_5b_executing-large-model beer_5_executing beer_6_qa beer_7_documentation beer_8_delivery beer_bugfixing beer_chain beer_cross-review beer_debt-collector_code beer_debt-collector_tests beer_setup beer_sonar-cli beer_supabase-local-dev beer_update-chain beer_vibecoder"
# Every skill folder an earlier version of this repository shipped and this one does not (renamed, folded
# into another, or removed). The single list: the installers remove them, uninstall.sh removes them and
# check-setup.sh reports them. A skill that is renamed or removed here gets its old name added.
RETIRED_SKILLS="0_process-guide 0c_bootstrap 1_brainstorming 1d_ui-mockup 1f_fast-track-spec 2a_frontend-design 2b_ui-mockup 2d_delivery-workspace 3a_cross-review 4a_checkpoint 4b_setup delivery-workspace handoff-refinement vibe-spike fac-start $UNPREFIXED_SKILLS inv-0a_product-vision inv-0b_intake inv-0_chain-guide inv-1a_clarification inv-1b_visual-companion inv-1c_frontend-design inv-1_concept inv-1d_fac_prototyping inv-1d_prototyping inv-1e_concept-sync inv-2b_handoff-package inv-2c_review-reconcile inv-2e_handoff-refinement inv-2_requirements-engineer inv-3_architecture inv-4_writing-plans inv-5b_executing-large-model inv-5_executing inv-6_qa inv-7_documentation inv-8_delivery inv-bugfixing inv-chain inv-cross-review inv-refactor-dreamer inv-sonar-cli inv-supabase-local-dev inv-update-chain inv-vibecoder beer_1d_fac_prototyping beer_refactor-dreamer $BEER_PREFIXED_SKILLS beerfac_4_writing-plans beerfac_5_executing beerfac_5b_executing-large-model beerfac_1b_visual-companion beerfac_chain beerfac_0_chain-guide beerfac_update-chain beerfac_2_requirements-engineer beerfac_2e_handoff-refinement"

NL='
'
has() { command -v "$1" >/dev/null 2>&1; }
ask() { # ask <question>: succeeds on y/yes
  local answer=""
  printf '%s [y/N] ' "$1" >&2
  read -r answer || true
  [ -t 0 ] || echo >&2 # a piped answer is not echoed; end the prompt line
  case "$answer" in y|Y|yes|Yes|YES) return 0 ;; esac
  return 1
}
show() { printf '%s\n' "$1" | sed 's/^/    /' >&2; }
lacks() { case "$missing_cmds " in *" $1 "*) return 0 ;; esac; return 1; }

tool_version() { # tool_version <command>: first dotted number in its --version output, or empty
  "$1" --version 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)+' | head -n 1 || true
}
version_ge() { # version_ge <have> <need>: numerically, part by part (1.10 > 1.9; missing parts are 0)
  local have="$1." need="$2." h n
  while [ -n "$need" ]; do
    h="${have%%.*}" n="${need%%.*}"
    have="${have#*.}" need="${need#*.}"
    case "$h" in ''|*[!0-9]*) h=0 ;; esac
    if [ "$h" -gt "$n" ]; then return 0; fi
    if [ "$h" -lt "$n" ]; then return 1; fi
  done
  return 0
}

gap() { # gap <name> <report line>: record a missing or outdated prerequisite
  missing="$missing$NL  - $1: $2"
  missing_cmds="$missing_cmds $1"
}
need() { # need <command> <minimum version or empty> <how to install>
  local v
  if ! has "$1"; then gap "$1" "$3"; return 0; fi
  v="$(tool_version "$1")"
  if [ -n "$2" ] && ! version_ge "$v" "$2"; then
    gap "$1" "found ${v:-an unknown version}, need >= $2: $3"
  else
    found="$found$NL  ✓ $1${v:+ $v}${2:+ (>= $2)}"
  fi
}

check_prereqs() { # sets $missing/$missing_cmds (what to fix) and $found (what is fine)
  missing="" missing_cmds="" found=""
  need claude "$REQ_CLAUDE" "curl -fsSL https://claude.ai/install.sh | bash, then run claude once to sign in"
  need codex "$REQ_CODEX" "macOS: brew install --cask codex; elsewhere: curl -fsSL https://chatgpt.com/codex/install.sh | sh; then run codex once to sign in"
  need git "$REQ_GIT" "install it with your package manager"
  case "${FACTORY_FORGE:-github}" in
    gitlab) need glab "$REQ_GLAB" "install it with your package manager (macOS: brew install glab) or from https://gitlab.com/gitlab-org/cli#installation, then sign in: glab auth login" ;;
    *) need gh "$REQ_GH" "install it with your package manager (macOS: brew install gh) or from https://cli.github.com, then sign in: gh auth login" ;;
  esac
  need jq "$REQ_JQ" "install it with your package manager (macOS: brew install jq); where that ships an older jq, take a release binary from https://github.com/jqlang/jq/releases"
  need node "$REQ_NODE" "install the current Node.js LTS, e.g. with nvm: nvm install --lts"
  # perl only backs compat.sh's timeout fallback (stock macOS); Linux has timeout built in.
  if ! has timeout && ! has gtimeout; then
    need perl "" "needed because timeout is absent; install it with your package manager"
  fi
  # The framework runs under the first bash on PATH (#!/usr/bin/env bash): the one running this.
  if version_ge "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}" "$REQ_BASH"; then
    found="$found$NL  ✓ bash ${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}.${BASH_VERSINFO[2]} (>= $REQ_BASH)"
  else
    gap bash "found $BASH_VERSION, need >= $REQ_BASH: macOS: brew install bash, and put it before /bin on PATH"
  fi
}

