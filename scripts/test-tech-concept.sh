#!/usr/bin/env bash
set -euo pipefail
export FACTORY_ENV=/dev/null
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/lib-rendered.sh"
for provider in claude codex antigravity; do
  skills="$RENDERED_ROOT/$provider/skills"
  tech="$skills/beerfac_1_tech-concept"
  for name in artifacts collector-inputs review; do
    grep -qF "references/$name.md" "$tech/SKILL.md"
    test -s "$tech/references/$name.md"
  done
  grep -qF 'Use beerfac_architecture for PROJ-<X>-<theme>' "$tech/SKILL.md"
  grep -qF -- "--also-focus concept --author-provider $provider" "$tech/references/review.md"
  for kind in code security tests; do
    gate="$skills/beerfac_debt-collector_$kind/references/promote.md"
    grep -qF 'Use beerfac_tech-concept' "$gate"
    if grep -Eq 'state init|projects next|Use beerfac_architecture' "$gate"; then exit 1; fi
  done
done
echo 'tech-concept: provider reviews and promotion handoffs passed'
