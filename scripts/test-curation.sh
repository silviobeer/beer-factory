#!/usr/bin/env bash
# factory check caps / factory check intake: a scenario transcript (exit code plus the full report) is
# compared with scripts/fixtures/curation/expected.txt, which was recorded from the retired
# curation-caps.sh and intake-seal-check.sh (now curation.sh caps|seal). `test-curation.sh --record` rewrites that file.
set -euo pipefail
export FACTORY_ENV="${FACTORY_ENV-/dev/null}" # the developer's factory .env (projects and docs folders) must not change the results

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/scripts/lib-portable.sh"
EXPECTED="$ROOT/scripts/fixtures/curation/expected.txt"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "test-curation: $*" >&2; exit 1; }

lines() { seq 1 "$1"; }
baseline() { # nine baseline files: seven required + two conditional UI files; capped files at their cap
  rm -rf "$R"; mkdir -p "$R/docs" "$R/src/feature" "$R/specs/intake"; cd "$R"
  { lines 20; printf '\n\n\n'; lines 10; } >docs/PRODUCT.md   # 30 non-blank + blanks
  lines 200 >docs/ARCHITECTURE.md; lines 120 >docs/GUIDELINES.md
  { printf "## Antipatterns\n## Known Debt\n"; lines 78; } >docs/review-checklist.md
  lines 60 >docs/security-baseline.md; lines 60 >docs/test-conventions.md
  lines 40 >AGENTS.md; lines 100 >src/feature/agent.md
  printf 'D-BOOTSTRAP-01 decided\n' >specs/intake/decisions.md
}

run() { # <label> <factory args…> — one transcript block: label, exit code, stdout, stderr
  local label="$1" rc=0; shift
  bash "$FACTORY" "$@" >"$TMP/out" 2>"$TMP/err" || rc=$?
  { echo "### $label (exit $rc)"; cat "$TMP/out"; echo "--- stderr"; cat "$TMP/err"; }
}

transcript() {
  R="$TMP/repo"
  baseline
  run "caps clean at the cap" check caps .
  run "caps default root" check caps
  for spec in "docs/PRODUCT.md 31" "docs/ARCHITECTURE.md 201" "docs/GUIDELINES.md 121" "docs/security-baseline.md 61" \
              "docs/review-checklist.md 81" "docs/test-conventions.md 61" "AGENTS.md 41" "src/feature/agent.md 101"; do
    set -- $spec; baseline; lines "$2" >"$1"
    run "caps breach $1" check caps .
  done
  baseline; printf 'x\n' >>docs/PRODUCT.md; run "caps product 31 non-blank" check caps .
  baseline; lines 81 >docs/DESIGN-SYSTEM.md; run "caps design-system breach" check caps .
  baseline; lines 80 >docs/DESIGN-SYSTEM.md; run "caps design-system at cap" check caps .
  baseline; mkdir -p src/other; lines 101 >src/other/agent.md; run "caps second agent.md breach" check caps .
  rm -rf "$R"; mkdir -p "$R"; cd "$R"
  run "caps empty repo warns" check caps .
  run "caps empty repo require-baseline" check caps --require-baseline .
  baseline; rm docs/PRODUCT.md; run "caps missing product warns" check caps .
  baseline; rm docs/PRODUCT.md; run "caps missing product require-baseline" check caps --require-baseline .

  baseline; rm docs/review-checklist.md; run "caps missing checklist warns" check caps .
  run "caps missing checklist require-baseline" check caps --require-baseline .
  baseline; printf '## Traps\n' >docs/GUIDELINES.md
  for i in $(seq 1 10); do printf '%s. Don’t X → instead Y — why here\n   continuation\n    - nested detail\n' "$i" >>docs/GUIDELINES.md; done
  printf '## Other\n- outside Traps\n' >>docs/GUIDELINES.md
  run "caps ten multiline numbered Traps" check caps .
  baseline; printf '## Traps\n' >docs/GUIDELINES.md
  for i in $(seq 1 11); do printf -- '- Don’t X → instead Y — why here\n' >>docs/GUIDELINES.md; done
  run "caps eleven Traps breach" check caps .
  run "intake eleven Traps breach" check intake .
  baseline; printf '## Traps\n## Other\n- not a trap\n' >docs/GUIDELINES.md
  run "caps empty Traps" check caps .

  for indent in '' ' ' '  ' '   '; do
    baseline; printf '## Traps\n' >docs/GUIDELINES.md
    for i in $(seq 1 10); do printf '%s- Trap %s\n%s  - nested detail\n' "$indent" "$i" "$indent" >>docs/GUIDELINES.md; done
    run "caps ten Traps at indent ${#indent}" check caps .
    printf '%s- Trap 11\n' "$indent" >>docs/GUIDELINES.md
    run "caps eleven Traps at indent ${#indent}" check caps .
    run "intake eleven Traps at indent ${#indent}" check intake .
  done
  baseline; printf '## Traps\n  1. Trap one\n     - nested detail\n   2. Trap two\n      1. nested detail\n## Other\n- outside\n' >docs/GUIDELINES.md
  run "caps numbered Traps with mixed top-level indentation" check caps .
  baseline; printf '## Traps\n- Trap one\n\nAnother list:\n\n  - Trap two\n    - nested detail\n' >docs/GUIDELINES.md
  run "caps paragraph-separated Traps lists" check caps .
  for header in '## Antipatterns' '## Known Debt'; do
    baseline; sed_i "\|^$header$|d" docs/review-checklist.md
    run "intake missing checklist header $header" check intake .
  done
  baseline; printf '```markdown\n## Antipatterns\n## Known Debt\n```\n' >docs/review-checklist.md
  run "intake fenced checklist headers are not sections" check intake .
  baseline; printf '~~~markdown\n## Antipatterns\n## Known Debt\n~~~\n## Antipatterns\n## Known Debt\n' >docs/review-checklist.md
  run "intake actual checklist headers after fence" check intake .
  baseline; printf '## Antipatterns\n## Known Debt\n' >docs/review-checklist.md
  run "intake thin checklist" check intake .

  baseline; run "intake sealable" check intake .
  baseline; run "intake default root" check intake
  for f in docs/PRODUCT.md docs/ARCHITECTURE.md docs/GUIDELINES.md docs/review-checklist.md docs/security-baseline.md docs/test-conventions.md AGENTS.md; do
    baseline; rm "$f"; run "intake missing $f" check intake .
  done
  for marker in '[extracted: src/a.ts]' '[assumed]' '[gap: who owns this]'; do
    baseline; printf '%s\n' "$marker" >>docs/GUIDELINES.md; run "intake marker $marker" check intake .
  done
  baseline; rm specs/intake/decisions.md; run "intake no decisions file" check intake .
  baseline; printf 'no ids\n' >specs/intake/decisions.md; run "intake decisions without D-BOOTSTRAP" check intake .
  baseline; mkdir -p src/components; run "intake components without design system" check intake .
  baseline; mkdir -p src/components; printf 'ds\n' >docs/DESIGN-SYSTEM.md; printf 'c\n' >docs/components.md; run "intake components documented" check intake .
  baseline; mkdir -p src/features/a/components; run "intake feature components undocumented" check intake .
  baseline; lines 201 >docs/ARCHITECTURE.md; run "intake cap breach" check intake .
  baseline; rm docs/PRODUCT.md AGENTS.md; printf '[gap]\n' >>docs/GUIDELINES.md; rm specs/intake/decisions.md; run "intake everything wrong" check intake .
}

for provider in claude codex; do
  FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"
  bash "$FACTORY" check caps --help | grep -q 'curation.sh caps' || fail "$provider: caps --help prints no usage"
  FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"
  R="$TMP/repo"; baseline
  printf '## Traps\n' >docs/GUIDELINES.md
  for i in $(seq 1 11); do printf '  - Trap %s\n    - nested detail\n' "$i" >>docs/GUIDELINES.md; done
  if bash "$FACTORY" check caps . >"$TMP/regression.out" 2>&1; then
    fail "$provider: eleven indented Traps incorrectly pass caps"
  fi
  grep -q 'Traps 11/10 entries' "$TMP/regression.out" || fail "$provider: wrong indented Trap count"
  baseline; printf '## Antipatterns\n' >docs/review-checklist.md
  if bash "$FACTORY" check intake . >"$TMP/regression.out" 2>&1; then
    fail "$provider: checklist without Known Debt incorrectly seals"
  fi
  baseline; printf '## Known Debt\n' >docs/review-checklist.md
  if bash "$FACTORY" check intake . >"$TMP/regression.out" 2>&1; then
    fail "$provider: checklist without Antipatterns incorrectly seals"
  fi
  transcript >"$TMP/$provider.txt"
  if [ "${1:-}" = "--record" ]; then cp "$TMP/$provider.txt" "$EXPECTED"; echo "test-curation: recorded $EXPECTED"; exit 0; fi
  diff -u "$EXPECTED" "$TMP/$provider.txt" || fail "$provider transcript differs from $EXPECTED"
done
echo "test-curation: ok"

# check.completed: caps on a PROJ branch (proj/PROJ-<X>) records one event in <projects>/PROJ-<X>-<theme>/logs/events.jsonl
# (strict logging, so a lost event fails); the report and exit code equal a run with logging off. seal, --help, another
# branch and a missing PROJ folder record nothing.
PROJECTS="$TMP/projects"; EVENTS="$PROJECTS/PROJ-1-demo/logs/events.jsonl"; mkdir -p "$PROJECTS/PROJ-1-demo"
git init -q "$TMP/projrepo"; git -C "$TMP/projrepo" symbolic-ref HEAD refs/heads/proj/PROJ-1
FACTORY="$ROOT/skills/beerfac_factory/scripts/factory"
logged() { # <expected-rc> <factory args…> — compares the run with logging on and off
  local want="$1" on=0 off=0; shift
  FACTORY_PROJECTS_DIR="$PROJECTS" FACTORY_LOG=off bash "$FACTORY" "$@" >"$TMP/off.out" 2>"$TMP/off.err" || off=$?
  FACTORY_PROJECTS_DIR="$PROJECTS" FACTORY_LOG_STRICT=1 bash "$FACTORY" "$@" >"$TMP/on.out" 2>"$TMP/on.err" || on=$?
  [ "$on" -eq "$want" ] && [ "$off" -eq "$want" ] || { cat "$TMP/on.err" >&2; fail "check.completed: $* exit $on (logging on) / $off (off), expected $want"; }
  cmp -s "$TMP/on.out" "$TMP/off.out" && cmp -s "$TMP/on.err" "$TMP/off.err" || { diff "$TMP/off.out" "$TMP/on.out" >&2; fail "check.completed: logging changed the report of $*"; }
}
event_count() { if [ -f "$EVENTS" ]; then wc -l <"$EVENTS" | tr -d ' '; else echo 0; fi; }
expect_event() { # <count> <jq condition on the last event>
  [ "$(event_count)" -eq "$1" ] || { cat "$EVENTS" >&2 2>/dev/null; fail "check.completed: expected $1 event(s), found $(event_count)"; }
  jq -e --slurp ".[-1] | .type == \"check.completed\" and .proj == \"PROJ-1\" and .theme == \"demo\" and .step == \"7\"
    and .data.check == \"caps\" and .data.step == \"7\" and (.data.duration_ms | type == \"number\") and $2" "$EVENTS" >/dev/null \
    || { cat "$EVENTS" >&2; fail "check.completed: last event does not match: $2"; }
}
R="$TMP/projrepo/work"
baseline; logged 0 check caps .
expect_event 1 '.status == "ok" and .data.ok == true and .data.exit_code == 0 and .data.errors == 0 and .data.warnings == 0'
baseline; lines 201 >docs/ARCHITECTURE.md; lines 41 >AGENTS.md; logged 0 check caps .
expect_event 2 '.status == "ok" and .data.ok == true and .data.exit_code == 0 and .data.errors == 0 and .data.warnings == 2'
baseline; rm docs/PRODUCT.md docs/review-checklist.md; logged 0 check caps .
expect_event 3 '.status == "ok" and .data.warnings == 2'
logged 1 check caps --require-baseline .
expect_event 4 '.status == "failed" and .data.errors == 2 and .data.warnings == 0'
baseline; logged 1 check intake .; logged 0 check caps --help # intake: no decisions under the absolute projects folder
[ "$(event_count)" -eq 4 ] || fail "check.completed: seal or --help recorded an event"
git -C "$TMP/projrepo" symbolic-ref HEAD refs/heads/main; logged 0 check caps .
git -C "$TMP/projrepo" symbolic-ref HEAD refs/heads/proj/PROJ-2; logged 0 check caps .
[ "$(event_count)" -eq 4 ] || fail "check.completed: recorded off a PROJ branch or without a PROJ folder"
# A failing counter inside caps fails the check with its exit code, logged or not (errexit stays active in caps).
git -C "$TMP/projrepo" symbolic-ref HEAD refs/heads/proj/PROJ-1
mkdir -p "$TMP/stub"; real_awk="$(command -v awk)"
printf '#!/usr/bin/env bash\ncase "$*" in *"## Traps"*) echo 0; exit 42 ;; esac\nexec %q "$@"\n' "$real_awk" >"$TMP/stub/awk"; chmod +x "$TMP/stub/awk"
baseline; PATH="$TMP/stub:$PATH" logged 42 check caps .
expect_event 5 '.status == "failed" and .data.exit_code == 42'
echo "test-curation: check.completed ok"
