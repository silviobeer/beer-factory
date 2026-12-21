#!/usr/bin/env bash
# preflight.sh — P0 tool/auth preflight against the CONCEPT.md §7 CLI list.
#
# Checks presence AND auth state (not just command -v), including a bounded
# live probe per provider (claude hard, codex degradable). Behavior per §7:
#   - HARD tool missing/unauth -> exit 1 = stop condition, never skipped silently
#     (git, gh or glab + auth, claude + live probe, node, jq;
#      coderabbit + auth only when opted in, see below)
#   - coderabbit + auth are opt-in: hard only when wave-gate-config.json sets
#     coderabbit.enabled=true; otherwise a logged skip. No readable config yet
#     (preflight can run before the plan exists) means the default applies:
#     CodeRabbit is off. An invalid coderabbit value is a hard stop.
#   - skippable tool missing   -> logged skip (optional PROJ-end sonar tooling, supabase)
#   - codex missing/unauth/probe-fail -> NOT fatal: degraded single-provider
#                                 run, recorded in state.json and flagged in
#                                 the morning report + PR body (never silent)
#   - agent-browser            -> hard when frontend.routes exist
# Env: PREFLIGHT_PROBE_TIMEOUT (default 90) · PREFLIGHT_SKIP_LIVE_PROBE=1 · PREFLIGHT_CODEX_INACTIVE=1
#      skips the LLM probes (test use only — never for real overnight runs)
# Writes the preflight block into state.json via state.sh when it exists;
# otherwise prints the report only.
#
# Usage:  preflight.sh <proj-x> <theme>
# Exit:   0 ok (possibly degraded) · 1 hard tool missing (stop condition) · 64 usage
set -euo pipefail

PROJ="${1:-}"; THEME="${2:-}"
if [ -z "$PROJ" ] || [ -z "$THEME" ]; then
  echo "Usage: $0 <proj-x> <theme>" >&2
  exit 64
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Sibling Stage 2 helpers may not be next to this script yet (preflight runs
# BEFORE the framework copy step on a fresh target): fall back to the
# installed skill trees so a lone repo copy of preflight.sh still works.
resolve_helper() { # <name> -> path on stdout, or return 1
  local n="$1" p
  for p in "$SCRIPT_DIR/$n" \
           "${CLAUDE_HOME:+$CLAUDE_HOME/skills/beerfac_4-dev/scripts/$n}" \
           "$HOME/.claude/skills/beerfac_4-dev/scripts/$n" \
           "${AGENTS_HOME:+$AGENTS_HOME/skills/beerfac_4-dev/scripts/$n}" \
           "$HOME/.agents/skills/beerfac_4-dev/scripts/$n" \
           "${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills/beerfac_4-dev/scripts/$n"; do
    [ -n "$p" ] && [ -f "$p" ] && { echo "$p"; return 0; }
  done
  return 1
}

STATE_SH="$(resolve_helper state.sh || echo "$SCRIPT_DIR/state.sh")"
# The projects folder (factory-env.sh): FACTORY_PROJECTS_DIR from the factory .env, else specs/ in this repo.
_factory_env=""
for _p in "$SCRIPT_DIR/factory-env.sh" \
          "$SCRIPT_DIR/../../beerfac_factory/scripts/factory-env.sh" \
          "${CLAUDE_HOME:+$CLAUDE_HOME/skills/beerfac_factory/scripts/factory-env.sh}" \
          "$HOME/.claude/skills/beerfac_factory/scripts/factory-env.sh" \
          "${AGENTS_HOME:+$AGENTS_HOME/skills/beerfac_factory/scripts/factory-env.sh}" \
          "$HOME/.agents/skills/beerfac_factory/scripts/factory-env.sh" \
          "${ANTIGRAVITY_HOME:-$HOME/.gemini/config}/skills/beerfac_factory/scripts/factory-env.sh"; do
  [ -n "$_p" ] && [ -f "$_p" ] && { _factory_env="$_p"; break; }
done
if [ -n "$_factory_env" ]; then source "$_factory_env"; load_factory_env; fi
PROJECTS_ROOT="${FACTORY_PROJECTS_DIR:-specs}"
BASE="${PROJECTS_ROOT}/PROJ-${PROJ}-${THEME}"
GATE_CFG="$BASE/3-4_plan/wave-gate-config.json"

HARD_MISSING=()
SKIPPED=()
DEGRADED_REASON=""
CODEX_STATE="ok"

say()  { echo "  $*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# Preflight runs in the control checkout's shell, which may not be the same
# session any secret (SONAR_TOKEN or otherwise) was exported into.
_compat_sh="$(resolve_helper compat.sh)" || { echo "preflight: compat.sh not found" >&2; exit 1; }
source "$_compat_sh"
_env_local_sh="$(resolve_helper env-local.sh)" || { echo "preflight: env-local.sh not found" >&2; exit 1; }
source "$_env_local_sh"
resource_exit() {
  local rc="$1"
  if [ "$rc" -eq 64 ] || [ "$rc" -eq 77 ]; then
    if [ -f "$BASE/state.json" ]; then
      "$STATE_SH" set "$PROJ" "$THEME" .preflight "$(jq -cn --arg at "$(now_iso)" --argjson rc "$rc" '{at:$at,ok:false,hard_missing:["host-resources"],skipped:[],resource_exit:$rc}')" >/dev/null
    fi
  fi
  exit "$rc"
}
if ! resource_lease_held; then
  resource_rc=0
  resource_run "$GATE_CFG" preflight bash "$0" "$@" || resource_rc=$?
  resource_exit "$resource_rc"
fi

# check.completed telemetry (best-effort): one event in the PROJ's event log on every exit of the preflight run that
# does the work (the lease holder below, not the re-exec wrapper); a silent no-op without the PROJ folder or log.mjs.
# FACTORY_LOG_STRICT=1 only: an event that could not be written fails a passing preflight.
_check_ms() { local t="${EPOCHREALTIME:-}"; t="${t/[.,]/}"; if [ -n "$t" ]; then echo $((10#$t / 1000)); else echo $((SECONDS * 1000)); fi; }
CHECK_STARTED="$(_check_ms)" CHECK_SHELL="$BASHPID"
emit_check() { # EXIT trap: the script's exit status stays as it was; subshells that inherit it (compat.sh's lock_acquire
  # chains onto the EXIT trap) record nothing
  local rc=$? log ok=false status=failed errors="${#HARD_MISSING[@]}" ms
  [ "$BASHPID" = "$CHECK_SHELL" ] && [ -d "$BASE" ] && log="$(resolve_helper log.mjs)" || return 0
  if [ "$rc" -eq 0 ]; then ok=true; status=ok; elif [ "$errors" -eq 0 ]; then errors=1; fi
  ms=$(( $(_check_ms) - CHECK_STARTED ))
  if ! node "$log" emit "$PROJ" "$THEME" check.completed --step 5 --status "$status" --duration-ms "$ms" \
      --data "{\"check\":\"preflight\",\"ok\":$ok,\"exit_code\":$rc,\"errors\":$errors,\"warnings\":${#SKIPPED[@]},\"duration_ms\":$ms,\"step\":\"5\"}" >/dev/null \
      && [ "${FACTORY_LOG_STRICT:-}" = 1 ] && [ "$rc" -eq 0 ]; then
    exit 1
  fi
}
_check_owner="$(trap -p EXIT | sed -E "s/^trap -- '(.*)' EXIT$/\1/")"
eval "trap -- 'emit_check${_check_owner:+; $_check_owner}' EXIT"

resource_check "$GATE_CFG" preflight || resource_exit "$?"
agent_browser_contract() {
  agent-browser open --help >/dev/null 2>&1 \
    && agent-browser snapshot --help >/dev/null 2>&1 \
    && agent-browser errors --help >/dev/null 2>&1
}

echo "→ P0 preflight (PROJ-${PROJ}-${THEME})"

# coderabbit.enabled is optional in wave-gate-config.json; default (absent/false/no config) = off, opt-in with true.
CODERABBIT_ENABLED=false
if [ -f "$GATE_CFG" ] && have jq; then
  if jq -e 'if has("coderabbit") then (.coderabbit | type=="object" and ((keys - ["enabled"]) | length==0) and ((has("enabled") | not) or (.enabled | type=="boolean"))) else true end' "$GATE_CFG" >/dev/null 2>&1; then
    CODERABBIT_ENABLED=$(jq -r '.coderabbit.enabled | if type=="boolean" then . else false end' "$GATE_CFG")
  else
    say "❌ coderabbit must be an object with an optional boolean 'enabled' (hard — invalid CodeRabbit policy)"
    HARD_MISSING+=("coderabbit-config")
  fi
fi

# --- host cores vs. resources.test_workers (information only: never a failure, never the exit code) ---
# PREFLIGHT_CORES_OVERRIDE replaces the detected core count for this info line only (test use).
HOST_CORES="${PREFLIGHT_CORES_OVERRIDE:-}"
[ -n "$HOST_CORES" ] || HOST_CORES=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || true)
case "$HOST_CORES" in ''|*[!0-9]*) HOST_CORES='?' ;; esac
TEST_WORKERS=""
if [ -f "$GATE_CFG" ] && have jq; then
  TEST_WORKERS=$(jq -r '.resources.test_workers | select(type=="number") | tostring' "$GATE_CFG" 2>/dev/null || true)
fi
TW_SHOWN="$TEST_WORKERS"
[ -n "$TW_SHOWN" ] || TW_SHOWN="unset (the test runner's own default)"
say "ℹ host: ${HOST_CORES} cores; resources.test_workers=${TW_SHOWN}"
case "$TEST_WORKERS" in ''|*[!0-9]*|0|0[0-9]*) ;; *)
  if [ "$HOST_CORES" != '?' ] && [ $((TEST_WORKERS * 4)) -lt "$HOST_CORES" ]; then
    say "ℹ test_workers=${TEST_WORKERS} uses a fraction of the ${HOST_CORES} cores; measure a higher value (beerfac_4-dev/references/wave-gate-config.md)"
  fi ;;
esac

# --- hard tools ---------------------------------------------------------
FORGE_CLI="$(forge_cli)" # gh or glab, per FACTORY_FORGE or the host of origin
for tool in git "$FORGE_CLI" claude node jq coderabbit unlink; do
  [ "$tool" != coderabbit ] || [ "$CODERABBIT_ENABLED" = true ] || continue # not opted in: logged skip with the auth check below
  if have "$tool"; then say "✓ $tool"; else say "❌ $tool MISSING (hard)"; HARD_MISSING+=("$tool"); fi
done

# Optional GNU tools: information only, the portable fallbacks in compat.sh cover their absence.
have flock || say "– flock absent: exclusive mkdir-lock fallback in use (optional: brew install flock)"
[ "${TIMEOUT_BIN[0]}" != perl ] || say "– timeout absent: built-in perl fallback in use (optional: brew install coreutils)"

# npm or pnpm — hard when the project builds with node (package.json present)
APP_ROOT="."
[ -f "$GATE_CFG" ] && have jq && APP_ROOT=$(jq -r 'if (.app_root | type) == "string" then .app_root else "." end' "$GATE_CFG" 2>/dev/null || echo .)
case "$APP_ROOT" in ''|/*|..|../*|*/..|*/../*) APP_ROOT="." ;; esac # an invalid app_root is the plan validator's and worktree.sh's job to refuse
if [ -f "$APP_ROOT/package.json" ]; then
  if have pnpm || have npm; then say "✓ npm/pnpm"; else say "❌ npm/pnpm MISSING (hard — package.json present)"; HARD_MISSING+=("npm/pnpm"); fi
else
  say "– npm/pnpm: no $APP_ROOT/package.json, not required"
fi

# agent-browser — hard when frontend routes are planned
if [ -f "$GATE_CFG" ] && have jq && jq -e '[.frontend.routes[]?] | length > 0' "$GATE_CFG" >/dev/null 2>&1; then
  if have agent-browser && agent_browser_contract; then
    say "✓ agent-browser (frontend waves planned; open/snapshot/errors contract)"
  else
    say "❌ agent-browser MISSING or incompatible (hard — frontend waves planned)"
    HARD_MISSING+=("agent-browser")
  fi
else
  if have agent-browser; then say "✓ agent-browser"; else say "– agent-browser missing: no frontend waves planned — skip"; SKIPPED+=("agent-browser"); fi
fi

# --- auth states + bounded live probes (§7: not just command -v) --------
# The two LLM probes prove each provider can actually complete a headless
# call before an unattended run depends on it. PREFLIGHT_SKIP_LIVE_PROBE=1
# skips them for fast test runs only — never set it for a real overnight run.
PROBE_TIMEOUT="${PREFLIGHT_PROBE_TIMEOUT:-90}"
CLAUDE_STATE="ok"

if have "$FORGE_CLI"; then
  if forge_auth_ok; then say "✓ $FORGE_CLI auth"; else say "❌ $FORGE_CLI auth BROKEN (hard): run $FORGE_CLI auth login"; HARD_MISSING+=("$FORGE_CLI-auth"); fi
fi
if [ "$CODERABBIT_ENABLED" != true ]; then
  say "– coderabbit + auth skipped: opt-in, not enabled in wave-gate-config (coderabbit.enabled is not true)"
  SKIPPED+=("coderabbit: not enabled (opt-in)")
elif have coderabbit; then
  if coderabbit auth status >/dev/null 2>&1; then
    say "✓ coderabbit auth"
  else
    say "❌ coderabbit auth BROKEN (hard — gate component, §7)"
    HARD_MISSING+=("coderabbit-auth")
  fi
fi
# A retry's CodeRabbit review covers only the fix diff, which (like every review range) also contains the gate's own evidence
# commits; an existing .coderabbit.yaml that does not filter that evidence out lets CodeRabbit review it. Advice only: this
# never adds to HARD_MISSING and never changes the exit code.
if [ "$CODERABBIT_ENABLED" = true ]; then
  for cr_yaml in .coderabbit.yaml .coderabbit.yml; do
    [ -f "$cr_yaml" ] || continue
    cr_missing=()
    grep -Fq '!specs/**/5_progress/**' "$cr_yaml" || cr_missing+=('"!specs/**/5_progress/**"')
    grep -Fq '!specs/**/findings.json' "$cr_yaml" || cr_missing+=('"!specs/**/findings.json"')
    grep -Fq '!specs/**/logs/**' "$cr_yaml" || cr_missing+=('"!specs/**/logs/**"')
    if [ "${#cr_missing[@]}" -gt 0 ]; then
      say "⚠ WARNING: $cr_yaml lacks the path filter(s) ${cr_missing[*]} under reviews.path_filters — gate evidence (progress, review output, ledgers, event logs) would be reviewed as code. Add them (see beerfac_4-dev/references/coderabbit-template.yaml); this is a warning only"
    fi
    break
  done
fi
if have claude; then
  if [ "${PREFLIGHT_SKIP_LIVE_PROBE:-0}" = "1" ]; then
    say "– claude live probe SKIPPED (PREFLIGHT_SKIP_LIVE_PROBE=1 — test use only)"
  elif "${TIMEOUT_BIN[@]}" --foreground "$PROBE_TIMEOUT" claude -p "Reply with exactly: OK" </dev/null >/dev/null 2>&1; then
    say "✓ claude live probe (bounded, ${PROBE_TIMEOUT}s)"
  else
    say "❌ claude live probe FAILED (hard — it hosts the factory)"
    CLAUDE_STATE="unauthenticated"
    HARD_MISSING+=("claude-probe")
  fi
fi

# --- codex: preferred, degradable (§7) ----------------------------------
if [ "${PREFLIGHT_CODEX_INACTIVE:-0}" = "1" ]; then
  CODEX_STATE="inactive"
  DEGRADED_REASON="codex deliberately disabled (PREFLIGHT_CODEX_INACTIVE=1)"
elif ! have codex; then
  CODEX_STATE="missing"
  DEGRADED_REASON="codex CLI missing"
elif ! codex login status >/dev/null 2>&1; then
  CODEX_STATE="unauthenticated"
  DEGRADED_REASON="codex CLI unauthenticated"
elif [ "${PREFLIGHT_SKIP_LIVE_PROBE:-0}" = "1" ]; then
  say "– codex live probe SKIPPED (PREFLIGHT_SKIP_LIVE_PROBE=1 — test use only)"
elif ! "${TIMEOUT_BIN[@]}" --foreground "$PROBE_TIMEOUT" codex exec --sandbox read-only --skip-git-repo-check "Reply with exactly: OK" </dev/null >/dev/null 2>&1; then
  CODEX_STATE="unauthenticated"
  DEGRADED_REASON="codex live probe failed"
fi
if [ "$CODEX_STATE" = "ok" ]; then
  say "✓ codex auth + live probe (dual-provider run)"
else
  say "⚠ codex ${CODEX_STATE} → DEGRADED single-provider run; reviews fall back to MODEL-opposite (claude -p --model); flagged in morning report + PR body"
fi

# --- skippable tools (auth checked when present; broken auth = logged skip) --
for tool in sonar sonar-scanner; do
  if have "$tool"; then say "✓ $tool"; else say "– $tool missing: skip (logged)"; SKIPPED+=("$tool"); fi
done
SUPABASE_AVAILABLE=false
if have supabase; then
  say "✓ supabase"; SUPABASE_AVAILABLE=true
elif have npx && npx --no-install supabase --version </dev/null >/dev/null 2>&1; then
  say "✓ supabase (via npx)"; SUPABASE_AVAILABLE=true
else
  say "– supabase missing: skip (logged)"; SKIPPED+=("supabase")
fi

# Git worktrees of this repo share ONE local Supabase Postgres instance
# (same supabase/config.toml project_id). A worktree that never re-checks
# the DB's actually-applied migrations against its OWN supabase/migrations/
# can silently trust a schema another worktree advanced out from under it
# (see migration-drift-check.sh) — the with-shared-lock only serializes
# concurrent migrations, not this sequential drift.
if [ "$SUPABASE_AVAILABLE" = true ] && [ -d supabase/migrations ]; then
  if DRIFT_SH="$(resolve_helper migration-drift-check.sh)"; then
    if bash "$DRIFT_SH" "$PROJ" "$THEME"; then
      say "✓ local Supabase DB matches this worktree's migrations"
    else
      say "❌ local Supabase DB has migrations this worktree's supabase/migrations/ doesn't (hard — see message above; run \`supabase db reset\` from this worktree)"
      HARD_MISSING+=("migration-drift")
    fi
  else
    say "⚠ migration-drift-check.sh not found — cannot verify the local DB matches this worktree's migrations"
  fi
fi
if have sonar; then
  if [ -n "${SONAR_TOKEN:-}" ] || sonar auth status >/dev/null 2>&1; then
    say "✓ sonar auth (SONAR_TOKEN or auth status)"
  else
    say "– optional PROJ-end sonar auth unverified (no SONAR_TOKEN); required Sonar analysis must still provide scanner auth and fail closed"
    SKIPPED+=("sonar-auth")
  fi
fi

_env_has_sonar_token() {
  local f="$1" line val found=1
  [ -f "$f" ] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in SONAR_TOKEN=*)
      val="${line#SONAR_TOKEN=}"
      val="${val%\"}"; val="${val#\"}"; val="${val%\'}"; val="${val#\'}"
      case "$val" in
        *[!$' \t']*) found=0 ;;
        *) found=1 ;;
      esac
    ;; esac
  done < "$f"
  return "$found"
}

# --- Sonar policy: only configured or explicitly required analysis is mandatory ---
# sonar_cmd remains required plan metadata; it alone does not require analysis.
# A wrapped scanner still needs an engine and scanner auth when analysis is required.
if [ -f "$GATE_CFG" ] && ! have jq; then
  say "– Sonar policy check skipped: jq missing"
elif [ -f "$GATE_CFG" ] && ! jq -e 'type == "object" and (if has("sonar_required") then (.sonar_required | type == "boolean") else true end)' "$GATE_CFG" >/dev/null 2>&1; then
  say "❌ sonar_required must be boolean when present (hard — invalid Sonar policy)"
  HARD_MISSING+=("sonar_required")
elif [ -e sonar-project.properties ] || { [ -f "$GATE_CFG" ] && have jq && jq -e '.sonar_required == true' "$GATE_CFG" >/dev/null 2>&1; }; then
  if [ -f "$GATE_CFG" ] && ! have jq; then
    say "– Sonar command check skipped: jq missing"
  elif [ ! -f "$GATE_CFG" ] || ! jq -e '.sonar_cmd | select(type=="string" and test("\\S"))' "$GATE_CFG" >/dev/null 2>&1; then
    say "❌ required Sonar analysis needs a non-empty sonar_cmd"
    HARD_MISSING+=("sonar_cmd")
  else
    sonar_cmd=$(jq -r '.sonar_cmd' "$GATE_CFG")
    sonar_def="$sonar_cmd"
    sonar_script=$(printf '%s' "$sonar_cmd" | sed -nE 's/^(npm run|pnpm run|pnpm|yarn) ([A-Za-z0-9:._-]+)$/\2/p')
    pkg_ok=true
    if [ -n "$sonar_script" ] && [ -f "$APP_ROOT/package.json" ]; then
      if ! sonar_def=$(jq -r --arg s "$sonar_script" '.scripts[$s] // ""' "$APP_ROOT/package.json" 2>/dev/null); then
        say "❌ $APP_ROOT/package.json is not valid JSON (hard)"
        HARD_MISSING+=("package-json")
        pkg_ok=false
      fi
    fi

    if [ "$pkg_ok" = true ]; then
      sonar_engine=""
      if have sonar-scanner; then
        sonar_engine="sonar-scanner on PATH"
      elif printf '%s' "$sonar_def" | grep -qE '@sonar/scan|sonarqube-scanner|sonar-scanner'; then
        sonar_engine="npm-wrapped scanner engine"
      fi

      sonar_auth=""
      if [ -n "${SONAR_TOKEN:-}" ]; then
        sonar_auth="SONAR_TOKEN in env"
      elif printf '%s' "$sonar_def" | grep -q '\.env\.local' \
        && _env_has_sonar_token .env.local; then
        sonar_auth="SONAR_TOKEN sourced from .env.local by sonar_cmd"
      fi

      if [ -z "$sonar_engine" ]; then
        say "❌ no scanner engine for sonar_cmd '$sonar_cmd' (hard — no sonar-scanner on PATH and no npm-wrapped scanner in its definition)"
        HARD_MISSING+=("sonar-scanner")
      elif [ -z "$sonar_auth" ]; then
        say "❌ SONAR_TOKEN not reachable by sonar_cmd (hard — not in env and not in an .env.local the command sources; \`sonar auth status\` alone does not authenticate the scanner, see sonar-cli skill)"
        HARD_MISSING+=("sonar-scanner-auth")
      else
        say "✓ scanner engine ($sonar_engine), auth ($sonar_auth) for required Sonar analysis"
      fi
    fi
  fi
elif [ -f "$GATE_CFG" ]; then
  say "– Sonar skipped (project not configured)"
  SKIPPED+=("sonar: project not configured")
fi

# Framework-owned files are versioned for the run but must not inherit the
# target repo's formatting policy. Keep the lock out of git as well.
if [ -f biome.json ]; then
  if ! have node; then
    say "❌ node missing — cannot merge Biome ignores into biome.json (hard)"
    HARD_MISSING+=("biome-config")
  elif node - <<'NODE'
const fs = require("fs");
const { execFileSync } = require("child_process");
const path = "biome.json";
try {
  const raw = fs.readFileSync(path, "utf8");
  const config = JSON.parse(raw);
  const ignored = [
    ".claude/settings.json",
    "scripts/dev-status.mjs",
    "scripts/dev-browser.mjs",
    "scripts/dev-delivery.mjs",
    "scripts/dev-evidence.mjs",
    "scripts/dev-gate.mjs",
    "scripts/dev-next.mjs",
    "scripts/dev-plan-check.mjs",
    "scripts/dev-run.mjs",
    "scripts/dev-worker.mjs",
    "scripts/dev-worktree.mjs",
    "scripts/validate-prds.mjs",
    "scripts/validate-architecture.mjs",
    "scripts/validate-wave-plan.mjs",
    "scripts/document-parser.mjs",
    "scripts/architecture-parser.mjs",
    "scripts/validate-concept.mjs",
    "scripts/proj-questions.mjs",
    "scripts/render.mjs",
    "scripts/compile-context.mjs",
    "scripts/story-slice.mjs",
    "scripts/projects-root.mjs",
    "scripts/sync-framework.mjs",
    "scripts/log.mjs",
    "scripts/findings.mjs",
    "scripts/findings-store.mjs",
    "scripts/quality.mjs",
    "scripts/gen-component-registry.mjs",
    "scripts/timeline.mjs",
    ".factory-helpers.json"
  ];
  config.files ??= {};
  // Biome 2 removed `files.ignore` in favour of negated patterns in
  // `files.includes`, and rejects the old key outright — writing it makes
  // `biome check` exit non-zero on configuration alone. Follow whichever form
  // the target repo already uses; otherwise use the installed Biome major.
  if (Array.isArray(config.files.includes)) {
    const negations = ignored.map((f) => `!${f}`);
    config.files.includes = [...new Set([...config.files.includes, ...negations])];
  } else if (Array.isArray(config.files.ignore)) {
    config.files.ignore = [...new Set([...(config.files.ignore ?? []), ...ignored])];
  } else {
    let major = config.$schema?.match(/\/schemas\/(\d+)(?:\.|\/)/)?.[1];
    for (const command of ["biome", "./node_modules/.bin/biome"]) {
      if (major) break;
      try {
        major = execFileSync(command, ["--version"], { encoding: "utf8" }).match(/\b(\d+)\./)?.[1];
      } catch {}
    }
    if (!major) throw new Error("Cannot determine Biome major version; add $schema to biome.json");
    if (Number(major) >= 2) config.files.includes = ["**", ...ignored.map((f) => `!${f}`)];
    else config.files.ignore = ignored;
  }
  // Keep the target's own indentation: this file is linted by the formatter it
  // configures, so reflowing it to two spaces fails a tab-indented repo's lint.
  const indent = /^\t/m.test(raw) ? "\t" : 2;
  fs.writeFileSync(path, JSON.stringify(config, null, indent) + "\n");
} catch (error) {
  console.error(`biome.json: ${error.message}`);
  process.exit(1);
}
NODE
  then
    say "✓ Biome ignores merged for framework-owned files"
  else
    say "❌ failed to merge Biome ignores into biome.json (hard — JSONC/invalid JSON or missing \$schema)"
    HARD_MISSING+=("biome-config")
  fi
elif [ ! -f biome.jsonc ]; then
  printf '%b\n' '{' '\t"files": {' '\t\t"includes": [' '\t\t\t"**",' \
    '\t\t\t"!.claude/settings.json",' \
    '\t\t\t"!scripts/dev-status.mjs",' \
    '\t\t\t"!scripts/dev-browser.mjs",' \
    '\t\t\t"!scripts/dev-delivery.mjs",' \
    '\t\t\t"!scripts/dev-evidence.mjs",' \
    '\t\t\t"!scripts/dev-gate.mjs",' \
    '\t\t\t"!scripts/dev-next.mjs",' \
    '\t\t\t"!scripts/dev-plan-check.mjs",' \
    '\t\t\t"!scripts/dev-run.mjs",' \
    '\t\t\t"!scripts/dev-worker.mjs",' \
    '\t\t\t"!scripts/dev-worktree.mjs",' \
    '\t\t\t"!scripts/validate-prds.mjs",' \
    '\t\t\t"!scripts/validate-architecture.mjs",' \
    '\t\t\t"!scripts/validate-wave-plan.mjs",' \
    '\t\t\t"!scripts/document-parser.mjs",' \
    '\t\t\t"!scripts/architecture-parser.mjs",' \
    '\t\t\t"!scripts/validate-concept.mjs",' \
    '\t\t\t"!scripts/proj-questions.mjs",' \
    '\t\t\t"!scripts/render.mjs",' \
    '\t\t\t"!scripts/compile-context.mjs",' \
    '\t\t\t"!scripts/story-slice.mjs",' \
    '\t\t\t"!scripts/projects-root.mjs",' \
    '\t\t\t"!scripts/sync-framework.mjs",' \
    '\t\t\t"!scripts/log.mjs",' \
    '\t\t\t"!scripts/findings.mjs",' \
    '\t\t\t"!scripts/findings-store.mjs",' \
    '\t\t\t"!scripts/quality.mjs",' \
    '\t\t\t"!scripts/gen-component-registry.mjs",' \
    '\t\t\t"!scripts/timeline.mjs",' \
    '\t\t\t"!.factory-helpers.json"' \
    '\t\t]' '\t}' '}' > biome.json
  say "✓ Biome ignores created for framework-owned files"
else
  say "⚠ biome.jsonc detected — add framework-owned scripts + .claude/settings.json + .factory-helpers.json to files.ignore before the setup commit"
fi
if ! grep -qxF '.state.lock' .gitignore 2>/dev/null; then
  if [ -s .gitignore ] && [ -n "$(tail -c1 .gitignore)" ]; then printf '\n' >> .gitignore; fi
  printf '.state.lock\n' >> .gitignore
fi

# --- worker context: compile check once a plan folder exists (HARD) -------
if [ -d "$BASE/3-4_plan" ]; then
  if COMPILER="$(resolve_helper compile-context.mjs)" \
     && node "$COMPILER" check "$PROJ" "$THEME" >/dev/null 2>&1; then
    say "✓ worker context check (every story maps to a role, budgets hold)"
  else
    say "❌ worker context check FAILED (budget breach, unassignable story, outdated manifest, or compiler missing — hard) — run: bash scripts/factory render context check $PROJ $THEME"
    HARD_MISSING+=("context-check")
  fi
else
  say "– worker context check skipped: no plan folder ($BASE/3-4_plan) yet"
fi

# --- repo structure: migration state of the curated baseline -------------
# BACKSTOP, never a stop condition. The design-system decision belongs to
# beerfac_1b_wireframing (recorded under "Design System State" in
# layout-decision.md) — by P0 it is normally already made. This block catches
# the repos that never went through UI discovery, and it only reports: absence
# is legitimate (backend-only repos, repos predating the design system), and a
# hand-written registry cannot be clobbered because gen-component-registry.mjs
# refuses to overwrite a file it did not generate.
HAS_COMPONENTS=false
if [ -d src/components ]; then
  HAS_COMPONENTS=true
elif find src/features -maxdepth 2 -type d -name components 2>/dev/null | grep -q .; then
  HAS_COMPONENTS=true
fi

if [ "$HAS_COMPONENTS" = true ]; then
  if [ ! -f docs/components.md ]; then
    say "– docs/components.md missing but components exist — generate it: node scripts/gen-component-registry.mjs (installed by setup subskill step 5)"
    SKIPPED+=("components-registry-missing")
  elif ! grep -q "GENERATED by scripts/gen-component-registry.mjs" docs/components.md; then
    say "– docs/components.md is hand-written — the generator will refuse to overwrite it. One-time migration:"
    say "   1) move each entry's purpose + variants/sizes/states into a doc block above the component export"
    say "   2) node scripts/gen-component-registry.mjs --force · 3) review the diff before committing"
    say "   Skipping the migration is fine — the wave gate's registry step reports it and moves on."
    SKIPPED+=("components-registry-hand-written")
  else
    say "✓ docs/components.md generated"
  fi
fi

if [ -f docs/DESIGN-SYSTEM.md ]; then
  DS_LINES="$(wc -l < docs/DESIGN-SYSTEM.md | tr -d ' ')"
  if [ "$DS_LINES" -gt 80 ]; then
    say "– docs/DESIGN-SYSTEM.md is ${DS_LINES}/80 lines — P7 curation caps will breach; move detail to the /dev/components showcase"
    SKIPPED+=("design-system-over-cap")
  else
    say "✓ docs/DESIGN-SYSTEM.md ${DS_LINES}/80 lines"
  fi
elif [ "$HAS_COMPONENTS" = true ]; then
  say "– no docs/DESIGN-SYSTEM.md — UI work without design rules; run beerfac_1c_frontend-design, or proceed knowingly (a knowing skip recorded in layout-decision.md is expected here — do not re-ask)"
  SKIPPED+=("design-system-missing")
fi

# --- record + verdict ---------------------------------------------------
OK=true
[ ${#HARD_MISSING[@]} -eq 0 ] || OK=false

if [ -f "$BASE/state.json" ]; then
  PREFLIGHT_JSON="$(jq -n \
    --arg at "$(now_iso)" \
    --argjson ok "$OK" \
    --argjson hard "$(printf '%s\n' "${HARD_MISSING[@]:-}" | jq -R . | jq -s 'map(select(length > 0))')" \
    --argjson skipped "$(printf '%s\n' "${SKIPPED[@]:-}" | jq -R . | jq -s 'map(select(length > 0))')" \
    --arg claude "$CLAUDE_STATE" \
    --arg codex "$CODEX_STATE" \
    '{at: $at, ok: $ok, hard_missing: $hard, skipped: $skipped, providers: {claude: $claude, codex: $codex}}')"
  "$STATE_SH" set "$PROJ" "$THEME" .preflight "$PREFLIGHT_JSON" >/dev/null
  if [ "$CODEX_STATE" != "ok" ]; then
    "$STATE_SH" set "$PROJ" "$THEME" .degraded true >/dev/null
    "$STATE_SH" set "$PROJ" "$THEME" .degraded_reason "$DEGRADED_REASON" >/dev/null
  else
    "$STATE_SH" set "$PROJ" "$THEME" .degraded false >/dev/null
    "$STATE_SH" set "$PROJ" "$THEME" .degraded_reason null >/dev/null
  fi
  say "✓ preflight block written to $BASE/state.json"
else
  say "⚠ $BASE/state.json missing — report not persisted (run Checkpoint 1 via beerfac_4-dev first)"
fi

if [ "$OK" = false ]; then
  echo "❌ preflight FAILED — hard tools missing: ${HARD_MISSING[*]}" >&2
  echo "→ NEXT ACTION: stop condition (§8) — install/authenticate the tools above, then re-run." >&2
  exit 1
fi

if [ "$CODEX_STATE" != "ok" ]; then
  echo "✓ preflight ok (DEGRADED single-provider)"
else
  echo "✓ preflight ok"
fi
