#!/usr/bin/env bash
# cross-review.sh — opposite-provider review for factory artifacts.
#
# Every input is embedded in the prompt (with source line numbers). Reviewers
# are instructed not to run commands, so the gate does not depend on a CLI
# sandbox or user namespaces. With --author-provider it also works before P0:
# findings are printed for the human and no state.json/ledger is required.
#
# Usage:
#   cross-review.sh <concept|requirements|architecture|plan|qa|docs> <proj-x> <theme>
#     --artifacts <file...> [--ground-truth <file...>]
#     [--author-provider claude|codex|antigravity] [--author-model M] [--author-key K]
#     [--also-focus <concept|requirements|architecture|plan,...>]
#     [--joint] [--personas [chen,weber,...]] [--persist] [--require-provider claude|codex]
#     [--round N] [--diff-base SHA] [--diff-paths <git-pathspec...>] [--timeout S]
# Exit: 0 clean/no blocking findings; 3 Critical/High findings; 1 infra error;
#       64 invalid invocation.
#
# Telemetry (inside a PROJ folder only; a free-standing review logs nothing), via log.mjs into
# <projects>/PROJ-<X>-<theme>/logs/events.jsonl, best-effort (FACTORY_LOG_STRICT=1: exit 1 on a failed event):
#   review.completed  every finished call (status ok|blocked) and every adapter failure (status failed): mode, round,
#                     findings_added, blocking/advisory of this call, open_blocking, payload_bytes, prompt_bytes,
#                     omissions + omitted_paths, reviewer_provider/model, author_provider/model, joint, degraded_fallback,
#                     personas, persisted;
#                     duration_ms on the envelope, refs.review_mode.
#   loop.iteration    one per completed call = one round (--round): kind cross_review; in qa mode p6_qa_fix, since
#                     the qa rounds ARE the P6 fix loop (persona panel = round 1, each fix batch's re-verification the
#                     next) and state.sh closes that loop at P6:done/blocked.
#   loop.closed       kind cross_review (not qa) when this call ends the producing skill's loop: a clean round (no
#                     finding at all, none open blocking) or the automatic cap (round 3, SKILL.md). Manual rounds past
#                     the cap close only on a clean round. Each call is one round, so only those two ends are visible
#                     to the script.
set -euo pipefail
_compat_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$_compat_dir/compat.sh" ]; then source "$_compat_dir/compat.sh"; else source "$_compat_dir/../../beerfac_5_implementing/scripts/compat.sh"; fi
# The projects folder from the factory .env; a project synced before factory-env.sh existed
# uses specs/.
_factory_env="$_compat_dir/factory-env.sh"; [ -f "$_factory_env" ] || _factory_env="$_compat_dir/../../beerfac_factory/scripts/factory-env.sh"
if [ -f "$_factory_env" ]; then source "$_factory_env"; load_factory_env; fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
START_MS="$(now_ms)"
CROSS_REVIEW_AUTO_ROUNDS=3 # the automatic maximum of the producing skill's review loop (SKILL.md)
MODE="${1:-}"; PROJ="${2:-}"; THEME="${3:-}"
usage() {
  echo "Usage: cross-review.sh <concept|requirements|architecture|plan|qa|docs> <proj-x> <theme> --artifacts <file...> [--ground-truth <file...>] [--author-provider claude|codex|antigravity] [--author-model M] [--author-key K] [--also-focus M,...] [--joint] [--personas [chen,weber,...]] [--persist] [--require-provider claude|codex] [--round N] [--diff-base SHA] [--diff-paths <git-pathspec...>] [--timeout S]" >&2
  exit 64
}
[ -n "$MODE" ] && [ -n "$PROJ" ] && [ -n "$THEME" ] || usage
shift 3
case "$MODE" in concept|requirements|architecture|plan|qa|docs) ;; *) echo "cross-review.sh: unknown mode '$MODE'" >&2; exit 64 ;; esac

ARTIFACTS=(); GROUND_TRUTH=(); DIFF_PATHS=(); ALSO_FOCUS=(); AUTHOR_KEY=""; AUTHOR_PROVIDER=""; AUTHOR_MODEL=""
PERSONA_KEYS=(chen weber sharma mueller rodriguez takahashi gruber); PERSONA_SEL=()
persona_key() { # last or first name of one of the seven QA personas -> canonical key
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    chen|sarah) echo chen ;; weber|marcus) echo weber ;; sharma|priya) echo sharma ;;
    mueller|thomas) echo mueller ;; rodriguez|elena) echo rodriguez ;; takahashi|ken) echo takahashi ;;
    gruber|greta) echo gruber ;;
    *) return 1 ;;
  esac
}
ROUND=1; DIFF_BASE=""; TIMEOUT=600; JOINT=0; QA_PERSONAS=0; PERSIST_REQUESTED=0; REQUIRED_PROVIDER=""; EXPLICIT_AUTHOR=0; MAX_CONTEXT_BYTES="${CROSS_REVIEW_MAX_CONTEXT_BYTES:-900000}"
while [ $# -gt 0 ]; do
  case "$1" in
    --artifacts) shift; while [ $# -gt 0 ] && [ "${1#--}" = "$1" ]; do ARTIFACTS+=("$1"); shift; done ;;
    --ground-truth) shift; while [ $# -gt 0 ] && [ "${1#--}" = "$1" ]; do GROUND_TRUTH+=("$1"); shift; done ;;
    --author-key) AUTHOR_KEY="${2:?}"; shift 2 ;;
    --also-focus) IFS=, read -r -a ALSO_FOCUS <<<"${2:?}"; shift 2 ;;
    --author-provider) AUTHOR_PROVIDER="${2:?}"; EXPLICIT_AUTHOR=1; shift 2 ;;
    --author-model) AUTHOR_MODEL="${2:?}"; shift 2 ;;
    --joint) JOINT=1; shift ;;
    --personas) QA_PERSONAS=1; shift
      if [ $# -gt 0 ] && [ "${1#--}" = "$1" ]; then # optional comma list: a subset of the seven personas
        case ",$1," in *,,*) echo "cross-review.sh: --personas list has an empty entry: '$1'" >&2; exit 64 ;; esac
        IFS=, read -r -a _names <<<"$1"; shift
        for _n in "${_names[@]}"; do
          _k="$(persona_key "$_n")" || { echo "cross-review.sh: unknown persona '$_n' (chen, weber, sharma, mueller, rodriguez, takahashi, gruber)" >&2; exit 64; }
          case " ${PERSONA_SEL[*]-} " in *" $_k "*) ;; *) PERSONA_SEL+=("$_k") ;; esac
        done
      fi ;;
    --persist) PERSIST_REQUESTED=1; shift ;;
    --require-provider) REQUIRED_PROVIDER="${2:?}"; shift 2 ;;
    --round) ROUND="${2:?}"; shift 2 ;;
    --diff-base) DIFF_BASE="${2:?}"; shift 2 ;;
    --diff-paths) shift; while [ $# -gt 0 ] && [ "${1#--}" = "$1" ]; do DIFF_PATHS+=("$1"); shift; done ;;
    --timeout) TIMEOUT="${2:?}"; shift 2 ;;
    *) echo "cross-review.sh: unknown option $1" >&2; usage ;;
  esac
done
[ ${#ARTIFACTS[@]} -gt 0 ] || { echo "cross-review.sh: --artifacts required" >&2; usage; }
[ ${#DIFF_PATHS[@]} -eq 0 ] || [ -n "$DIFF_BASE" ] || { echo "cross-review.sh: --diff-paths requires --diff-base" >&2; exit 64; }
[[ "$ROUND" =~ ^[1-9][0-9]*$ ]] || { echo "cross-review.sh: --round must be a positive integer" >&2; exit 64; }
[[ "$MAX_CONTEXT_BYTES" =~ ^[0-9]+$ ]] || { echo "cross-review.sh: CROSS_REVIEW_MAX_CONTEXT_BYTES must be a non-negative integer" >&2; exit 64; }
[ "$QA_PERSONAS" -eq 0 ] || { [ "$MODE" = qa ] && [ "$JOINT" -eq 0 ]; } || { echo "cross-review.sh: --personas is only valid for qa without --joint" >&2; exit 64; }
[ ${#ALSO_FOCUS[@]} -eq 0 ] || case "$MODE" in qa|docs) echo "cross-review.sh: --also-focus is not valid for $MODE" >&2; exit 64 ;; esac
for m in ${ALSO_FOCUS[@]+"${ALSO_FOCUS[@]}"}; do
  case "$m" in concept|requirements|architecture|plan) [ "$m" != "$MODE" ] || { echo "cross-review.sh: --also-focus repeats mode '$m'" >&2; exit 64; } ;; *) echo "cross-review.sh: --also-focus takes concept|requirements|architecture|plan, got '$m'" >&2; exit 64 ;; esac
done
case "$AUTHOR_PROVIDER" in ""|claude|codex|antigravity) ;; *) echo "cross-review.sh: --author-provider must be claude, codex or antigravity" >&2; exit 64 ;; esac
case "$REQUIRED_PROVIDER" in ""|claude|codex) ;; *) echo "cross-review.sh: --require-provider must be claude or codex" >&2; exit 64 ;; esac
# The persona panel reviews a diff: a bad base or an empty diff fails here, before any provider probe or worker.
if [ "$QA_PERSONAS" -eq 1 ] && [ -n "$DIFF_BASE" ]; then
  git rev-parse --verify "$DIFF_BASE^{commit}" >/dev/null 2>&1 || { echo "cross-review.sh: invalid --diff-base $DIFF_BASE" >&2; exit 1; }
  ! git diff --quiet --no-ext-diff "$DIFF_BASE..HEAD" ${DIFF_PATHS:+--} "${DIFF_PATHS[@]}" \
    || { echo "cross-review.sh: no changes between --diff-base $DIFF_BASE and HEAD${DIFF_PATHS:+ in the --diff-paths}; nothing for the persona panel to review (check .base_sha)" >&2; exit 1; }
fi

resolve() { if [ -f "$1" ]; then echo "$1"; else echo "$SCRIPT_DIR/$2"; fi; }
STATE_SH="$(resolve scripts/state.sh ../../beerfac_5_implementing/scripts/state.sh)"
LEDGER="$(resolve scripts/findings.mjs ../../beerfac_6_qa/scripts/findings.mjs)"
TMPL="$(resolve templates/cross-review-prompt.md.tmpl ../templates/cross-review-prompt.md.tmpl)"
LOG_MJS="$(resolve scripts/log.mjs ../../beerfac_5_implementing/scripts/log.mjs)"
[ -f "$TMPL" ] || { echo "cross-review.sh: prompt template not found" >&2; exit 1; }
PROJECTS_ROOT="${FACTORY_PROJECTS_DIR:-specs}" # the projects folder (factory-env.sh)
BASE="${PROJECTS_ROOT}/PROJ-${PROJ}-${THEME}"

# A supplied author is the pre-P0 path. It deliberately emits findings to the
# stage ledger without creating phase state.
PERSIST=0
if { [ "$EXPLICIT_AUTHOR" -eq 0 ] || [ "$PERSIST_REQUESTED" -eq 1 ]; } && [ -f "$BASE/state.json" ]; then
  [ -f "$STATE_SH" ] && [ -f "$LEDGER" ] || { echo "cross-review.sh: state exists but state.sh or findings.mjs is unavailable" >&2; exit 1; }
  PERSIST=1
fi
[ "$PERSIST_REQUESTED" -eq 0 ] || [ "$PERSIST" -eq 1 ] || { echo "cross-review.sh: --persist requires $BASE/state.json" >&2; exit 1; }
if [ -z "$AUTHOR_PROVIDER" ] && [ "$PERSIST" -eq 1 ]; then
  if [ -n "$AUTHOR_KEY" ]; then
    AUTHOR_PROVIDER="$(bash "$STATE_SH" get "$PROJ" "$THEME" ".authorship[\"$AUTHOR_KEY\"].author_provider // empty" 2>/dev/null || true)"
    AUTHOR_MODEL="$(bash "$STATE_SH" get "$PROJ" "$THEME" ".authorship[\"$AUTHOR_KEY\"].author_model // empty" 2>/dev/null || true)"
  fi
  if [ -z "$AUTHOR_PROVIDER" ]; then
    AUTHOR_PROVIDER="$(bash "$STATE_SH" get "$PROJ" "$THEME" '[(.lanes // [])[] | select(.role == "writer")] | last | .provider // empty' 2>/dev/null || true)"
    AUTHOR_MODEL="$(bash "$STATE_SH" get "$PROJ" "$THEME" '[(.lanes // [])[] | select(.role == "writer")] | last | .model // empty' 2>/dev/null || true)"
  fi
fi
[ -n "$AUTHOR_PROVIDER" ] || { echo "cross-review.sh: supply --author-provider before P0, or a resolvable state.json author" >&2; exit 1; }

codex_available() { command -v codex >/dev/null 2>&1 && codex login status >/dev/null 2>&1; }
claude_available() { command -v claude >/dev/null 2>&1 && claude auth status >/dev/null 2>&1; }
pick_review_model() { # strongest Claude model that is not the author's (alias or full id, case-insensitive), best first; QA personas take the strongest even when it is the author model
  local author_lc m
  author_lc="$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')"
  for m in ${CLAUDE_MODEL_RANK:-fable opus sonnet}; do
    [ "$QA_PERSONAS" -eq 1 ] && { echo "$m"; return 0; }
    case "$author_lc" in *"$m"*) ;; *) echo "$m"; return 0 ;; esac
  done
  echo "cross-review.sh: no Claude model left after excluding author model '${1:-}'" >&2; return 1
}
REVIEW_MODEL="${CLAUDE_REVIEW_MODEL:-$(pick_review_model "$AUTHOR_MODEL")}"; REVIEWERS=(); DEGRADED_FALLBACK=false
# The author's model vendor: Antigravity runs Gemini and Claude models, so its author routes like a Claude
# author when the model names a Claude model, else as a third vendor (Gemini) that both Claude and Codex oppose.
AUTHOR_VENDOR="$AUTHOR_PROVIDER"
if [ "$AUTHOR_PROVIDER" = antigravity ]; then
  case "$(printf '%s' "$AUTHOR_MODEL" | tr '[:upper:]' '[:lower:]')" in *claude*|*opus*|*sonnet*|*haiku*|*fable*) AUTHOR_VENDOR=claude ;; *) AUTHOR_VENDOR=gemini ;; esac
fi
if [ "$REQUIRED_PROVIDER" = codex ] && ! codex_available; then
  echo "cross-review.sh: Codex is required for this review but is unavailable or unauthenticated" >&2
  exit 1
fi
if [ "$JOINT" -eq 1 ]; then
  if codex_available; then REVIEWERS=("claude:${REVIEW_MODEL}" "codex:"); else REVIEWERS=("claude:${REVIEW_MODEL}"); DEGRADED_FALLBACK=true; fi
elif [ "$AUTHOR_VENDOR" = claude ]; then
  if codex_available; then REVIEWERS=("codex:"); else REVIEWERS=("claude:${REVIEW_MODEL}"); DEGRADED_FALLBACK=true; fi
elif [ "$AUTHOR_VENDOR" = gemini ]; then # either reviewer is another vendor: Claude first, Codex when Claude is out (not degraded)
  if [ "$REQUIRED_PROVIDER" = codex ] || { [ -z "$REQUIRED_PROVIDER" ] && ! claude_available && codex_available; }; then REVIEWERS=("codex:"); else REVIEWERS=("claude:${REVIEW_MODEL}"); fi
  [ "${REVIEWERS[0]}" != "codex:" ] || [ -n "$REQUIRED_PROVIDER" ] || echo "cross-review (${MODE}): Claude unavailable; the Gemini-authored artifact goes to Codex (another vendor, not degraded)" >&2
elif ! claude_available && [ "$MODE" = qa ] && [ "$QA_PERSONAS" -eq 1 ] && codex_available; then REVIEWERS=("codex:"); DEGRADED_FALLBACK=true
else REVIEWERS=("claude:${REVIEW_MODEL}"); fi
[ -z "$REQUIRED_PROVIDER" ] || [ "${REVIEWERS[0]%%:*}" = "$REQUIRED_PROVIDER" ] || { echo "cross-review.sh: required reviewer $REQUIRED_PROVIDER was not selected" >&2; exit 1; }
for reviewer in "${REVIEWERS[@]}"; do
  if [ "${reviewer%%:*}" = claude ] && ! claude_available; then
    echo "cross-review.sh: Claude is required for this review but is unavailable or unauthenticated" >&2
    exit 1
  fi
done
if [ "$DEGRADED_FALLBACK" = true ] && [ "$QA_PERSONAS" -eq 0 ] && [ -n "$AUTHOR_MODEL" ]; then
  _am_lc="$(printf '%s' "$AUTHOR_MODEL" | tr '[:upper:]' '[:lower:]')"
  _rm_lc="$(printf '%s' "$REVIEW_MODEL" | tr '[:upper:]' '[:lower:]')"
  case "$_am_lc" in *"$_rm_lc"*) echo "cross-review.sh: fallback reviewer equals author model" >&2; exit 1 ;; esac
  case "$_rm_lc" in *"$_am_lc"*) echo "cross-review.sh: fallback reviewer equals author model" >&2; exit 1 ;; esac
fi
PANEL_LABEL=seven; [ ${#PERSONA_SEL[@]} -eq 0 ] || [ ${#PERSONA_SEL[@]} -eq 7 ] || PANEL_LABEL="${#PERSONA_SEL[@]} selected"
[ "$QA_PERSONAS" -eq 0 ] || [ "$DEGRADED_FALLBACK" = false ] || echo "cross-review (qa): opposite provider unavailable; continuing ${PANEL_LABEL} QA personas with ${REVIEWERS[0]%%:*} ${REVIEWERS[0]#*:} (degraded, same vendor, strongest model)" >&2

FOCUS_ALL=""
# The review's own mode first; --also-focus appends the focus of further artifact kinds (one run, one record).
for FOCUS_MODE in "$MODE" ${ALSO_FOCUS[@]+"${ALSO_FOCUS[@]}"}; do
FOCUS=""
case "$FOCUS_MODE" in
  concept) FOCUS='- Product coherence: goal, users, scope, non-goals, success criteria and risks agree.\n- Buildability: no decision-critical ambiguity is deferred or disguised as a later concern.\n- Boundary discipline: no PRDs, architecture, final UI design or implementation plans in the concept; Experience Per UI describes what users see and do, with rough sketches only.\n- Grounding: claims about the existing product agree with the supplied context.\n- Cap-gaming: flag load-bearing scope, success criteria or constraints removed to fit the 150-line cap (fenced blocks not counted) while trivia remains.' ;;
  requirements) FOCUS='- Coverage and traceability: every approved concept, role, flow, state, constraint and mockup contract is represented exactly once; flag omissions, contradictions and invented scope.\n- Testability: Given/When/Then and acceptance criteria are observable, unambiguous, independently verifiable and include meaningful negative outcomes.\n- Edge behavior: permissions, empty and invalid data, failures, retries, limits, concurrency and security-sensitive paths have explicit expected behavior where relevant.\n- Cross-PRD consistency: identifiers, terminology, dependencies, preconditions and outcomes agree across the full PRD set.\n- Boundary discipline: requirements state product behavior and non-functional constraints without prematurely choosing architecture or implementation.' ;;
  architecture) FOCUS='- Decision completeness: architecture resolves the cross-cutting choices required by the concept and PRDs.\n- Feasibility: proposed data, integrations, APIs, ownership and operations fit the supplied system truth.\n- Traceability: no requirement or constraint is silently lost, contradicted, or overbuilt.\n- Risk: identify unsafe assumptions, missing failure paths, migration concerns, and non-functional gaps.\n- Baseline changes: every decision that contradicts or changes docs/ARCHITECTURE.md (stack, boundaries, data ownership, invariants) carries a Changes baseline line naming that section, and its Summary says what it supersedes; flag silent contradictions.\n- Module design: each module or service the architecture adds or reshapes is deep (much behaviour behind a small interface) and hides a design decision; flag shallow or pass-through modules, a format or rule known to several modules, PROJ-specific rules placed in a shared module, and a decoupled part that the current code reaches through more than one narrow contract.\n- Quality lenses: the Quality Attributes table lists all eight lenses; flag a lens marked no that the PRDs or the design trigger (tenant or personal data, growing volume, user-facing latency, multi-system writes, silent failures, multi-repository release, changes to existing data, new paid resources), and a High or Medium risk without a decision, an existing mechanism by path or an open question.\n- Release plan: when the PROJ ships more than one repository, adds config, flags or deployables, or changes existing data, the Release Plan orders every step from merge to production; flag a step without an owner, a verify that is the mutating command itself, a rollback that loses data, and a release order that breaks the old version of a consumer.\n- Summary fidelity: each decision'"'"'s and key flow'"'"'s Summary line is the only text implementers receive; flag one that drops, softens or contradicts a binding part of its decision or flow diagram, and an Affects list that omits a PRD it constrains.' ;;
  plan) FOCUS='- Executability: each task has clear file ownership, dependencies, acceptance criteria and verification.\n- Release plan: each code step of the architecture'"'"'s Release Plan is shipped by the task that cites it, in a wave that respects the step order.\n- Coverage: every relevant requirement and architecture decision is implemented exactly once.\n- Sequencing: waves are dependency-safe and expose shared-file or integration hazards.\n- Scope: reject invented work, hidden technical decisions, and plans that cannot be validated.' ;;
  qa) FOCUS='- Evidence integrity: QA claims are tied to supplied browser/test evidence, not implementation assertions. A clean change-stream hash can cover many tracked files; distinguish no net endpoint changes from zero matched paths. Matching endpoints do not prove absence of transient reverted writes, untracked-file content changes, ignored/excluded changes or HEAD movement.\n- Adversarial coverage: acceptance criteria, edge cases, security and regressions have meaningful attempts and negative controls.\n- Finding quality: severity, reproduction and anchors are actionable; do not silently downgrade a release-blocking result.\n- Release decision: reject READY when supplied evidence or the implementation diff leaves a Critical/High risk unaddressed.' ;;
  docs) FOCUS='- Trap placement: for every new GUIDELINES Trap, require evidence of a default wrong path or expensive/QA-invisible damage, plus a project-specific trigger, alternative and reason; reject generic role-rule duplicates, and route ordinary antipattern checks and Known Debt to review-checklist.\n- Factual accuracy: every statement describes supplied ground truth, not merely plans.\n- Stale claims: flag renamed, removed, or changed modules and flows.\n- Cap-gaming: flag load-bearing truth removed to meet a size cap while trivia remains.\n- Wrong promotions: reject durable rules promoted from one-off incidents.\n- Current state, not chronicle: docs/ARCHITECTURE.md describes the system as it is now; flag per-PROJ or "built in PROJ-n" sections and Changes baseline lines of the PROJ architecture whose section was not updated.' ;;
esac
if [ "$FOCUS_MODE" = "$MODE" ]; then FOCUS_ALL="$FOCUS"; else FOCUS_ALL+="\n\nAlso review the ${FOCUS_MODE} artifact(s) among the artifacts under review with these ${FOCUS_MODE}-mode criteria:\n${FOCUS}"; fi
done
FOCUS="$FOCUS_ALL"

MATERIAL=""
append_numbered() { # <kind> <path>
  local kind="$1" path="$2"
  [ -f "$path" ] || { echo "cross-review.sh: missing $kind file: $path" >&2; exit 1; }
  MATERIAL+=$'\n## '"$kind: $path"$'\n```text\n'
  MATERIAL+="$(cat -n -- "$path")"
  MATERIAL+=$'\n```\n'
}
for f in "${ARTIFACTS[@]}"; do append_numbered "Artifact under review" "$f"; done
for f in "${GROUND_TRUTH[@]}"; do append_numbered "Ground truth" "$f"; done
if [ -n "$DIFF_BASE" ]; then
  git rev-parse --verify "$DIFF_BASE^{commit}" >/dev/null 2>&1 || { echo "cross-review.sh: invalid --diff-base $DIFF_BASE" >&2; exit 1; }
  OMITTED_PATHS=""
  if [ ${#DIFF_PATHS[@]} -gt 0 ]; then
    ALL_DIFF_PATHS="$(git diff --name-only "$DIFF_BASE..HEAD" | sort)"
    SCOPED_DIFF_PATHS="$(git diff --name-only "$DIFF_BASE..HEAD" -- "${DIFF_PATHS[@]}" | sort)"
    OMITTED_PATHS="$(comm -23 <(printf '%s\n' "$ALL_DIFF_PATHS") <(printf '%s\n' "$SCOPED_DIFF_PATHS"))"
    MATERIAL+=$'\n## Diff scope\nGit pathspecs: `'
    MATERIAL+="$(printf '%s ' "${DIFF_PATHS[@]}")"
    MATERIAL+=$'`\n\nOmitted from diff ground truth (may be supplied separately above):\n```text\n'
    MATERIAL+="${OMITTED_PATHS:-none}"
    MATERIAL+=$'\n```\n'
  fi
  if [ "$MODE" = qa ]; then
    SNAPSHOT_PATHS=("${DIFF_PATHS[@]}"); [ ${#SNAPSHOT_PATHS[@]} -gt 0 ] || SNAPSHOT_PATHS=(.)
    MATCHED_PATHS="$(git ls-files -z -- "${SNAPSHOT_PATHS[@]}" | tr -cd '\0' | wc -c | tr -d ' ')"
    MATERIAL+=$'\n## Worktree change-stream snapshot (review invocation only)\n'
    MATERIAL+="Matched tracked paths: $MATCHED_PATHS"$'\n'
    MATERIAL+='Command: `(git status --porcelain=v1 -- <pathspecs>; git diff --no-ext-diff HEAD -- <pathspecs>) | git hash-object --stdin`'$'\nPathspecs: '
    MATERIAL+="$(printf '%q ' "${SNAPSHOT_PATHS[@]}")"$'\nHEAD: '"$(git rev-parse HEAD)"$'\nChange-stream hash: '
    MATERIAL+="$( { git status --porcelain=v1 -- "${SNAPSHOT_PATHS[@]}"; git diff --no-ext-diff HEAD -- "${SNAPSHOT_PATHS[@]}"; } | git hash-object --stdin)"
    MATERIAL+=$'\nA clean change stream is valid when tracked paths match; zero matched paths does not establish coverage. This records the current endpoint, not historical before/after snapshots. Matching endpoint hashes establish only no net selected status/diff change, not absence of transient reverted writes, untracked-file content changes, ignored/excluded changes or HEAD movement.\n'
  fi
  MATERIAL+=$'\n## Ground truth: git diff '"$DIFF_BASE"$'..HEAD\n```diff\n'
  MATERIAL+="$(git diff --no-ext-diff "$DIFF_BASE..HEAD" ${DIFF_PATHS:+--} "${DIFF_PATHS[@]}")"
  MATERIAL+=$'\n```\n'
fi
CONTEXT_BYTES="$(printf '%s' "$MATERIAL" | wc -c | tr -d ' ')"
if [ "$MAX_CONTEXT_BYTES" -gt 0 ] && [ "$CONTEXT_BYTES" -gt "$MAX_CONTEXT_BYTES" ]; then
  omitted_label="${OMITTED_PATHS:-none}"
  omitted_label="${omitted_label//$'\n'/, }"
  echo "cross-review.sh: embedded context is ${CONTEXT_BYTES} bytes, above configured limit ${MAX_CONTEXT_BYTES}; omitted changed paths: ${omitted_label}; narrow --diff-paths/inputs or raise CROSS_REVIEW_MAX_CONTEXT_BYTES for a provider that supports it" >&2
  exit 1
fi

# --- telemetry (best-effort; only inside a PROJ folder) ----------------------------------------------------------
log_event() { # <log.mjs args…>
  [ -d "$BASE" ] && [ -f "$LOG_MJS" ] && command -v node >/dev/null 2>&1 || return 0
  node "$LOG_MJS" "$@" >/dev/null && return 0
  if [ "${FACTORY_LOG_STRICT:-}" = 1 ]; then echo "cross-review.sh: event not recorded (FACTORY_LOG_STRICT=1)" >&2; exit 1; fi
  return 0
}
# Envelope flags every review event carries: the step from the mode while no state.json names the phase.
review_envelope() {
  local step
  case "$MODE" in concept) step=1 ;; requirements) step=2 ;; architecture) step=3 ;; plan) step=4 ;; qa) step=6 ;; docs) step=7 ;; esac
  [ -f "$BASE/state.json" ] || printf '%s\n' --step "$step"
  printf '%s\n' --refs "$(jq -cn --arg m "$MODE" '{review_mode: $m}')" --actor '{"kind":"script","provider":"local"}'
}
# review_event <ok|blocked|failed> [exit-code]: review.completed for this call.
review_event() {
  [ -d "$BASE" ] || return 0
  local status="$1" exit_code="${2:-}" envelope omitted personas prompt_bytes=0 reviewer_provider reviewer_model
  mapfile -t envelope < <(review_envelope)
  omitted="$(printf '%s\n' "${OMITTED_PATHS:-}" | jq -Rcs 'split("\n") | map(select(. != ""))')"
  personas=0; [ "$QA_PERSONAS" -eq 0 ] || personas="${#PERSONA_IDX[@]}"
  [ ! -f "${PROMPT_FILE:-}" ] || prompt_bytes="$(wc -c <"$PROMPT_FILE" | tr -d ' ')"
  reviewer_provider="${REVIEWER_PROVIDER:-${REVIEWERS[0]%%:*}}"; reviewer_model="${REVIEWER_MODEL:-${REVIEWERS[0]#*:}}"
  log_event emit "$PROJ" "$THEME" review.completed "${envelope[@]}" --status "$status" --duration-ms "$(( $(now_ms) - START_MS ))" \
    --data "$(jq -cn --arg mode "$MODE" --argjson round "$ROUND" --arg rp "$reviewer_provider" --arg rm "$reviewer_model" \
      --arg ap "$AUTHOR_PROVIDER" --arg am "$AUTHOR_MODEL" --argjson joint "$JOINT" --argjson deg "$DEGRADED_FALLBACK" --argjson personas "$personas" \
      --argjson persisted "$PERSIST" --argjson payload "$CONTEXT_BYTES" --argjson prompt "$prompt_bytes" --argjson omitted "$omitted" \
      --arg added "${FINDINGS_ADDED:-}" --arg blocking "${ROUND_BLOCKING:-}" --arg open "${BLOCKING:-}" --arg rc "$exit_code" \
      --arg focus "$(IFS=,; printf '%s' "${ALSO_FOCUS[*]-}")" '
      {mode: $mode, round: $round, reviewer_provider: $rp, author_provider: $ap, joint: ($joint == 1),
       degraded_fallback: $deg, personas: $personas, persisted: ($persisted == 1), payload_bytes: $payload,
       prompt_bytes: $prompt, omissions: ($omitted | length), omitted_paths: $omitted[0:50]}
      + (if $rm != "" then {reviewer_model: $rm} else {} end)
      + (if $am != "" then {author_model: $am} else {} end)
      + (if $focus != "" then {also_focus: ($focus | split(","))} else {} end)
      + (if $added != "" then {findings_added: ($added | tonumber), blocking: ($blocking | tonumber),
           advisory: (($added | tonumber) - ($blocking | tonumber))} else {} end)
      + (if $open != "" then {open_blocking: ($open | tonumber)} else {} end)
      + (if $rc != "" then {exit_code: ($rc | tonumber)} else {} end)')"
}
# review_loop_events: loop.iteration for this round; loop.closed (cross_review) when this round ends the loop.
review_loop_events() {
  [ -d "$BASE" ] || return 0
  local envelope kind=cross_review events ledger args
  mapfile -t envelope < <(review_envelope)
  [ "$MODE" != qa ] || kind=p6_qa_fix
  log_event loop "$PROJ" "$THEME" iteration --kind "$kind" --iteration "$ROUND" --blocking "$ROUND_BLOCKING" \
    --advisory "$((FINDINGS_ADDED - ROUND_BLOCKING))" "${envelope[@]}"
  [ "$kind" = cross_review ] || return 0
  { [ "$FINDINGS_ADDED" -eq 0 ] && [ "$BLOCKING" -eq 0 ]; } || [ "$ROUND" -eq "$CROSS_REVIEW_AUTO_ROUNDS" ] || return 0
  events="$(node "$LOG_MJS" query "$PROJ" "$THEME" --type loop.iteration,loop.closed --json 2>/dev/null || echo '[]')"; [ -n "$events" ] || events='[]'
  ledger="$(node "$LEDGER" list "$PROJ" "$THEME" --stage "$MODE" 2>/dev/null | jq -c '.findings // []' 2>/dev/null || echo '[]')"; [ -n "$ledger" ] || ledger='[]'
  # This loop: the iterations after the last close of this mode. Its findings: cross-review findings of the stage
  # ledger created or changed since that close (all of them before the first close).
  mapfile -t args < <(jq -rn --argjson ev "$events" --argjson f "$ledger" --arg mode "$MODE" --argjson round "$ROUND" \
    --argjson cap "$CROSS_REVIEW_AUTO_ROUNDS" --argjson clean "$([ "$FINDINGS_ADDED" -eq 0 ] && echo true || echo false)" '
    def blocking: .severity == "critical" or .severity == "high";
    def item($bucket; $reason): {bucket: $bucket, id, severity, summary: (.summary | tostring | .[0:200]), reason: $reason};
    [$ev[] | select(.data.kind == "cross_review" and .refs.review_mode == $mode)] as $mine
    | ([$mine | to_entries[] | select(.value.type == "loop.closed") | .key] | max // -1) as $last
    | [$mine[$last + 1:][] | select(.type == "loop.iteration")] as $loop
    | ($loop | group_by(.data.iteration) | map(last) | sort_by(.data.iteration)) as $iters
    | (if $last >= 0 then $mine[$last].ts else "" end) as $since
    | [$f[] | select((.source == "cross-review" or ((.sources // []) | index("cross-review")))
                     and (((.created_at // "") >= $since) or ((.updated_at // "") >= $since)))] as $found
    | [$found[] | select(.status == "open" and blocking)] as $open_blocking
    | [$found[] | select(.status == "open" and (blocking | not))] as $open_advisory
    | [$found[] | select(.status == "deferred")] as $deferred
    | (if ($open_blocking | length) > 0 then "escalated"
       elif $clean and $round == 1 and ($deferred | length) == 0 and ($open_advisory | length) == 0 then "first_pass"
       elif $clean and ($deferred | length) == 0 and ($open_advisory | length) == 0 then "resolved"
       else "resolved_with_deferred" end) as $outcome
    | ([$open_blocking[] | item("escalated"; "open Critical/High after the automatic rounds: the human decides")]
       + [$open_advisory[] | item("deferred"; "open Medium/Low: reported or deferred as debt")]
       + [$deferred[] | item("deferred"; "deferred")]) as $leftover
    | "--kind", "cross_review", "--cap", "\($cap)", "--iterations", "\($round)", "--outcome", $outcome,
      "--convergence", ([$iters[] | (.data.blocking // 0) + (.data.advisory // 0)] | map(tostring) | join(",")),
      "--entered-blocking", "\($iters[0].data.blocking // 0)", "--entered-advisory", "\($iters[0].data.advisory // 0)",
      "--fixed", "\([$found[] | select(.status == "fixed")] | length)",
      "--false-positive", "\([$found[] | select(.status == "false-positive")] | length)",
      "--reopened", "\([$found[] | .reopen_count // 0] | add // 0)",
      "--leftover-json", ($leftover | tojson)' 2>/dev/null)
  [ "${#args[@]}" -gt 0 ] || { [ "${FACTORY_LOG_STRICT:-}" != 1 ] || { echo "cross-review.sh: cross_review loop could not be derived" >&2; exit 1; }; return 0; }
  log_event loop "$PROJ" "$THEME" close "${args[@]}" "${envelope[@]}"
}

PROMPT_FILE="$(mktemp)"; OUT_A="$(mktemp)"; OUT_B="$(mktemp)"; QA_PERSONA_DIR="$(mktemp -d)"
trap 'rm -rf "$PROMPT_FILE" "$OUT_A" "$OUT_B" "$QA_PERSONA_DIR"' EXIT
FOCUS_RENDERED="$(printf '%b' "$FOCUS")"
# Do not use Bash's pattern replacement for embedded text: an artifact can
# contain `&`, which some shell configurations expand to the matched token.
# These placeholders occupy their own template lines, so direct line rendering
# preserves every artifact byte exactly.
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    '{{REVIEW_FOCUS}}') printf '%s\n' "$FOCUS_RENDERED" ;;
    '{{REVIEW_MATERIAL}}') printf '%s\n' "$MATERIAL" ;;
    *) line="${line//'{{MODE}}'/$MODE}"; line="${line//'{{AUTHOR_PROVIDER}}'/$AUTHOR_PROVIDER}"; printf '%s\n' "$line" ;;
  esac
done <"$TMPL" >"$PROMPT_FILE"

RESOURCE_CONFIG="$BASE/3-4_plan/wave-gate-config.json"
run_adapter() { local provider="${1%%:*}" model="${1#*:}" out="$2" prompt="${3:-$PROMPT_FILE}"; local args=(--prompt "$prompt" --timeout "$TIMEOUT" --resource-config "$RESOURCE_CONFIG"); [ -n "$model" ] && args+=(--model "$model"); bash "$SCRIPT_DIR/review-with-${provider}.sh" "${args[@]}" >"$out"; }
run_checked_adapter() {
  local reviewer="$1" out="$2" prompt="${3:-$PROMPT_FILE}" rc=0
  run_adapter "$reviewer" "$out" "$prompt" || rc=$?
  if [ "$rc" -ne 0 ]; then
    local classification=adapter-failure
    [ "$rc" -ne 75 ] || classification=provider-unavailable
    if [ "$rc" -eq 64 ] || [ "$rc" -eq 77 ]; then classification=infrastructure; fi
    jq -cn --arg mode "$MODE" --argjson round "$ROUND" --arg provider "${reviewer%%:*}" --arg model "${reviewer#*:}" --arg classification "$classification" --argjson exit_code "$rc" --arg at "$(now_iso)" \
      '{event:"cross-review-failed-attempt",mode:$mode,round:$round,provider:$provider,model:$model,classification:$classification,exit_code:$exit_code,at:$at}' >&2
  fi
  return "$rc"
}
RCS=(); OUT_FILES=("$OUT_A" "$OUT_B")
if [ "$QA_PERSONAS" -eq 1 ]; then
  # Tool-measured concerns leave the persona focus only when the project configured the tool.
  GATE_CFG="$BASE/3-4_plan/wave-gate-config.json"
  cfg_has() { [ -f "$GATE_CFG" ] && jq -e --arg k "$1" '(.[$k] // "") | type == "string" and test("\\S")' "$GATE_CFG" >/dev/null 2>&1; }
  WEBER_FOCUS='Find architecture, coupling, error-handling, testability and duplicate-domain-logic risks.'
  RODRIGUEZ_FOCUS='Find cross-wave coherence, scope-creep and next-PROJ architecture risks.'
  TAKAHASHI_FOCUS='Find YAGNI, abstraction, duplication, dead-path and needless-option risks; include a simplification sketch.'
  GRUBER_FOCUS='Find violations of the project rules supplied as ground truth (docs/GUIDELINES.md and AGENTS.md) in the diff. Check each rule that touches a changed file, one by one. For every finding quote the violated rule with its source file and heading, and anchor it to the code. Severity: high when the rule protects an interface contract, security or data integrity, or the change spreads recorded Known Debt; medium otherwise; low for purely formal deviations. Do not re-flag recorded Known Debt unless the change spreads it. If no rules file was supplied, emit one `low` finding with category `missing-baseline` saying so and still apply the smell baseline. Smell baseline (Fowler, Refactoring ch. 3), read against the diff even when the project documents nothing: Mysterious Name, Feature Envy, Data Clumps, Primitive Obsession, Repeated Switches, Shotgun Surgery, Divergent Change, Message Chains, Refused Bequest. A project rule always wins: where it endorses what a smell would flag, skip the smell. A smell is a judgement call, never a rule violation: severity `low`, category `smell`, summary starting `Possible <smell>:` and naming the fix. Leave speculative abstraction, duplication and pass-through wrappers to the minimalism persona.'
  ARCH_NOTE=' Dependency direction and import layering are machine-checked by the project (arch_rules_cmd); do not re-flag them.'
  cfg_has arch_rules_cmd && { WEBER_FOCUS+="$ARCH_NOTE"; RODRIGUEZ_FOCUS+="$ARCH_NOTE"; }
  cfg_has arch_rules_cmd && GRUBER_FOCUS+=' Dependency direction and import layering are machine-checked by the project (arch_rules_cmd); do not re-flag them.'
  cfg_has complexity_cmd && GRUBER_FOCUS+=' Complexity thresholds and mechanical duplication are machine-checked by the project (complexity_cmd); do not re-flag them.'
  cfg_has complexity_cmd && TAKAHASHI_FOCUS+=' Complexity thresholds and mechanical duplication are machine-checked by the project (complexity_cmd); do not re-flag them, only duplication of established project primitives.'
  PERSONAS=(
    'Dr. Sarah Chen — Security Lead|Find security/auth/injection/secret/authorization risks in the QA evidence and diff.'
    "Marcus Weber — Principal Engineer|$WEBER_FOCUS"
    'Priya Sharma — Performance Engineer|Find latency, N+1, unbounded work, bundle, cache and pagination risks.'
    'Thomas Mueller — SRE / Reliability Engineer|Find failure-mode, retry, idempotency, timeout, observability, race and resource-leak risks.'
    "Elena Rodriguez — Principal Architect|$RODRIGUEZ_FOCUS "'Also emit exactly one `low` finding with category `retrospective` whose summary is a 5-15 bullet retrospective (what should change for the next PROJ); it counts as a finding, so do not also emit review-clean.'
    "Ken Takahashi — Minimalism Engineer|$TAKAHASHI_FOCUS "'Also emit exactly one `low` finding with category `retrospective` whose summary is a 5-15 bullet retrospective (what to delete, inline, merge or avoid in the next PROJ); it counts as a finding, so do not also emit review-clean.'
    "Greta Gruber — Standards Reviewer|$GRUBER_FOCUS"
  )
  # No list = all seven in canonical order; a subset keeps that order, so its first persona is the probe.
  PERSONA_IDX=()
  for i in "${!PERSONA_KEYS[@]}"; do
    [ ${#PERSONA_SEL[@]} -eq 0 ] || case " ${PERSONA_SEL[*]} " in *" ${PERSONA_KEYS[$i]} "*) ;; *) continue ;; esac
    PERSONA_IDX+=("$i")
  done
  run_persona() { # index -> runs one persona worker; rc is the adapter exit code
    local i="$1" persona="${PERSONAS[$1]%%|*}" focus="${PERSONAS[$1]#*|}"
    { cat "$PROMPT_FILE"; printf '\n## Assigned QA persona\nYou are %s. %s\nReview only this discipline; emit the strict machine-readable findings contract.\n' "$persona" "$focus"; } > "$QA_PERSONA_DIR/$i.prompt"
    run_checked_adapter "${REVIEWERS[0]}" "$QA_PERSONA_DIR/$i.out" "$QA_PERSONA_DIR/$i.prompt"
  }
  for panel_attempt in 1 2; do
    OUT_FILES=(); panel_rc=0
    # The first chosen persona runs alone as a probe: quota or auth exhaustion costs one call, never the whole panel.
    # The rest run in batches of the host's max_parallel_commands (default 2): resource_run admits no more,
    # and a queued worker would hit its wait_seconds deadline (exit 77) during a long review.
    run_persona "${PERSONA_IDX[0]}" || panel_rc=$?
    cap="$(jq -r '.resources.max_parallel_commands // 2' "$RESOURCE_CONFIG" 2>/dev/null || echo 2)"
    case "$cap" in ''|*[!0-9]*|0) cap=2 ;; esac
    for ((n=1; panel_rc == 0 && n < ${#PERSONA_IDX[@]}; n+=cap)); do
      PERSONA_PIDS=()
      for i in "${PERSONA_IDX[@]:n:cap}"; do run_persona "$i" & PERSONA_PIDS+=($!); done
      for pid in "${PERSONA_PIDS[@]}"; do
        rc=0; wait "$pid" || rc=$?
        # Keep the first failure, but infrastructure failures (64/77) always win.
        if [ "$rc" -ne 0 ] && { [ "$panel_rc" -eq 0 ] || [ "$rc" -eq 64 ] || [ "$rc" -eq 77 ]; }; then panel_rc=$rc; fi
      done
    done
    [ "$panel_rc" -ne 0 ] || for i in "${PERSONA_IDX[@]}"; do OUT_FILES+=("$QA_PERSONA_DIR/$i.out"); done
    [ "$panel_rc" -ne 0 ] || break
    if [ "$panel_rc" -eq 75 ] && [ "$panel_attempt" -eq 1 ] && [ -z "$REQUIRED_PROVIDER" ] && [ "$DEGRADED_FALLBACK" = false ]; then
      alternative=codex; [ "${REVIEWERS[0]%%:*}" != codex ] || alternative=claude
      if "${alternative}_available"; then
        REVIEWERS=("$alternative:"); [ "$alternative" != claude ] || REVIEWERS=("claude:$REVIEW_MODEL")
        # For a Gemini author the other reviewer is still another vendor: not degraded.
        fallback_note="another vendor, not degraded"; [ "$AUTHOR_VENDOR" = gemini ] || { fallback_note=degraded; DEGRADED_FALLBACK=true; }
        echo "cross-review (qa): runtime provider unavailable; restarting all ${PANEL_LABEL} personas with $alternative ($fallback_note); failed partial outputs are discarded" >&2
        continue
      fi
    fi
    echo "cross-review.sh: adapter failed (exit $panel_rc) — review did not complete; no round recorded" >&2; review_event failed "$panel_rc"; if [ "$panel_rc" -eq 64 ] || [ "$panel_rc" -eq 77 ]; then exit "$panel_rc"; fi; exit 1
  done
elif [ ${#REVIEWERS[@]} -eq 2 ]; then
  run_checked_adapter "${REVIEWERS[0]}" "$OUT_A" & PID_A=$!
  run_checked_adapter "${REVIEWERS[1]}" "$OUT_B" & PID_B=$!
  set +e; wait "$PID_A"; RCS+=($?); wait "$PID_B"; RCS+=($?); set -e
else
  rc=0; run_checked_adapter "${REVIEWERS[0]}" "$OUT_A" || rc=$?
  if [ "$rc" -eq 75 ] && [ "$AUTHOR_VENDOR" = gemini ] && [ -z "$REQUIRED_PROVIDER" ]; then
    alternative=codex; [ "${REVIEWERS[0]%%:*}" != codex ] || alternative=claude
    if "${alternative}_available"; then
      REVIEWERS=("$alternative:"); [ "$alternative" != claude ] || REVIEWERS=("claude:$REVIEW_MODEL")
      echo "cross-review (${MODE}): runtime provider unavailable; retrying with $alternative (another vendor, not degraded)" >&2
      rc=0; run_checked_adapter "${REVIEWERS[0]}" "$OUT_A" || rc=$?
    fi
  fi
  RCS+=("$rc")
fi
for rc in "${RCS[@]}"; do [ "$rc" -eq 0 ] || { echo "cross-review.sh: adapter failed (exit $rc) — review did not complete; no round recorded" >&2; review_event failed "$rc"; if [ "$rc" -eq 64 ] || [ "$rc" -eq 77 ]; then exit "$rc"; fi; exit 1; }; done

ALL_LINES="$(cat "${OUT_FILES[@]}" 2>/dev/null | jq -cs 'map(select(type == "object") | .source = "cross-review") | unique_by([(.category // ""), (.file // ""), (.line // 0), .summary])[]' 2>/dev/null || true)"
FINDING_LINES="$(printf '%s\n' "$ALL_LINES" | jq -c 'select(.category != "review-clean")' 2>/dev/null || true)"
FINDINGS_ADDED="$(printf '%s\n' "$FINDING_LINES" | grep -c '^{' || true)"
ROUND_BLOCKING="$(printf '%s\n' "$FINDING_LINES" | jq -s '[.[] | select(.severity == "critical" or .severity == "high")] | length' 2>/dev/null || echo 0)"
REVIEWER_PROVIDER="${REVIEWERS[0]%%:*}"; REVIEWER_MODEL="${REVIEWERS[0]#*:}"; [ ${#REVIEWERS[@]} -eq 2 ] && { REVIEWER_PROVIDER="claude+codex"; REVIEWER_MODEL="$REVIEW_MODEL"; }; [ "$REVIEWER_PROVIDER" = codex ] && REVIEWER_MODEL="codex-default"

# Free-standing reviews have no PROJ directory and must not create one.
if [ ! -d "$BASE" ]; then
  [ -z "$FINDING_LINES" ] || printf '%s\n' "$FINDING_LINES"
  [ "$ROUND_BLOCKING" -eq 0 ] || { echo "cross-review (${MODE}): ${ROUND_BLOCKING} blocking finding(s)" >&2; exit 3; }
  echo "cross-review (${MODE}): clean — ${FINDINGS_ADDED} non-blocking finding(s) reported without a PROJ ledger" >&2
  exit 0
fi

if [ -n "$FINDING_LINES" ]; then printf '%s\n' "$FINDING_LINES" | node "$LEDGER" add "$PROJ" "$THEME" --stage "$MODE" >&2; fi
BLOCKING="$(node "$LEDGER" list "$PROJ" "$THEME" | jq '[.findings[]? | select(.status == "open") | select(.severity == "critical" or .severity == "high") | select(.source == "cross-review" or ((.sources // []) | index("cross-review")))] | length')"
REVIEW_STATUS=ok; [ "$BLOCKING" -eq 0 ] || REVIEW_STATUS=blocked
review_event "$REVIEW_STATUS"
review_loop_events
if [ "$PERSIST" -eq 0 ]; then
  [ -z "$FINDING_LINES" ] || printf '%s\n' "$FINDING_LINES"
  echo "cross-review (${MODE}): this call: ${ROUND_BLOCKING} Critical/High finding(s)" >&2
  [ "$BLOCKING" -eq 0 ] || { echo "cross-review (${MODE}): ${BLOCKING} open blocking finding(s)" >&2; exit 3; }
  echo "cross-review (${MODE}): findings saved in the stage folder; ${FINDINGS_ADDED} reported" >&2
  exit 0
fi
CURRENT="$(bash "$STATE_SH" get "$PROJ" "$THEME" '.cross_review // []' 2>/dev/null || echo '[]')"
PERSONAS_JSON='[]'  # optional record field: only a subset run lists its personas (absent = all seven)
[ "$QA_PERSONAS" -eq 0 ] || [ ${#PERSONA_IDX[@]} -eq 7 ] || PERSONAS_JSON="$(for i in "${PERSONA_IDX[@]}"; do echo "${PERSONA_KEYS[$i]}"; done | jq -Rcs 'split("\n") | map(select(. != ""))')"
RECORD="$(jq -n --arg mode "$MODE" --argjson round "$ROUND" --arg rp "$REVIEWER_PROVIDER" --arg rm "$REVIEWER_MODEL" --argjson deg "$DEGRADED_FALLBACK" --argjson fa "$FINDINGS_ADDED" --argjson personas "$PERSONAS_JSON" --arg at "$(now_iso)" '{mode:$mode,round:$round,reviewer_provider:(if $rp == "claude+codex" then "claude" else $rp end),reviewer_model:$rm,joint:($rp == "claude+codex"),degraded_fallback:$deg,findings_added:$fa,at:$at} + (if ($personas | length) > 0 then {personas:$personas} else {} end)')"
UPDATED="$(jq -c --argjson rec "$RECORD" '. + [$rec]' <<<"$CURRENT")"; bash "$STATE_SH" set "$PROJ" "$THEME" .cross_review "$UPDATED" >/dev/null
echo "cross-review (${MODE}, round ${ROUND}): this call: ${ROUND_BLOCKING} Critical/High finding(s)"
if [ "$BLOCKING" -gt 0 ]; then echo "cross-review (${MODE}, round ${ROUND}): ${BLOCKING} open Critical/High finding(s) in the ledger — BLOCKING."; exit 3; fi
echo "cross-review (${MODE}, round ${ROUND}): clean — ${FINDINGS_ADDED} non-blocking finding(s) ingested"
