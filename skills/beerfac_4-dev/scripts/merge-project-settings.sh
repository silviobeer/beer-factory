#!/usr/bin/env bash
# Merge the execution permissions template into the project's .claude/settings.json.
# Idempotent: re-running adds nothing new if template entries are already present.
# Deny list is additive too — never removes existing deny rules.
#
# Usage: bash scripts/merge-project-settings.sh [--dry-run]
#
# Relies on jq. Exits non-zero if jq is missing, template is missing, or merge fails.

set -euo pipefail

usage() {
  echo "Usage: bash scripts/merge-project-settings.sh [--dry-run]"
}

DRY_RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 64 ;;
  esac
done

PROJECT_SETTINGS=".claude/settings.json"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOCAL_TEMPLATE="$SCRIPT_DIR/../references/project-settings-template.json"
CLAUDE_DIR="${CLAUDE_HOME:-$HOME/.claude}"
if [[ -n "${CLAUDE_EXEC_TEMPLATE:-}" ]]; then
  TEMPLATE="$CLAUDE_EXEC_TEMPLATE"
elif [[ -f "$LOCAL_TEMPLATE" ]]; then
  TEMPLATE="$LOCAL_TEMPLATE"
else
  TEMPLATE="$CLAUDE_DIR/skills/beerfac_4-dev/references/project-settings-template.json"
fi

command -v jq >/dev/null 2>&1 || { echo "merge-project-settings: jq not installed" >&2; exit 2; }
[[ -f "$TEMPLATE" ]] || { echo "merge-project-settings: template not found at $TEMPLATE" >&2; exit 2; }

# Strip "_comment" + "$schema" from template, then union allow/deny arrays.
# defaultMode: project wins if explicitly set, otherwise template supplies it.
# hooks: per event, template entries are appended once (structural dedupe) —
# existing project hooks are never removed. env: project values win.
JQ_FILTER='
  (.[0] | del(._comment, ."$schema")) as $tpl
  | .[1] as $proj
  | $proj
    | .permissions.allow = (($proj.permissions.allow // []) + ($tpl.permissions.allow // []) | unique)
    | .permissions.deny  = (($proj.permissions.deny  // []) + ($tpl.permissions.deny  // []) | unique)
    | (if ($proj.permissions.defaultMode // null) == null and ($tpl.permissions.defaultMode // null) != null
       then .permissions.defaultMode = $tpl.permissions.defaultMode
       else . end)
    | .hooks = (
        ($proj.hooks // {}) as $ph
        | $ph + (($tpl.hooks // {}) | with_entries(.value = ((($ph[.key] // []) + .value) | unique)))
      )
    | .env = (($tpl.env // {}) + ($proj.env // {}))
    | (if .hooks == {} then del(.hooks) else . end)
    | (if .env == {} then del(.env) else . end)
'

if [[ -f "$PROJECT_SETTINGS" ]]; then
  MERGED=$(jq -s "$JQ_FILTER" "$TEMPLATE" "$PROJECT_SETTINGS")
else
  MERGED=$(printf '{}\n' | jq -s "$JQ_FILTER" "$TEMPLATE" -)
fi

if [[ "$DRY_RUN" == "1" ]]; then
  printf '%s\n' "$MERGED"
  exit 0
fi

mkdir -p "$(dirname "$PROJECT_SETTINGS")"
TMP=$(mktemp "${PROJECT_SETTINGS}.tmp.XXXXXX")
trap 'rm -f "${TMP:-}"' EXIT
if [[ -f "$PROJECT_SETTINGS" ]]; then
  cp -p "$PROJECT_SETTINGS" "$TMP"
else
  chmod 0644 "$TMP"
fi
printf '%s\n' "$MERGED" > "$TMP"
mv "$TMP" "$PROJECT_SETTINGS"
echo "merge-project-settings: .claude/settings.json updated ($(jq '.permissions.allow | length' "$PROJECT_SETTINGS") allow, $(jq '.permissions.deny | length' "$PROJECT_SETTINGS") deny)"
