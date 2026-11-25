#!/usr/bin/env bash
# Lint guard: GNU-only tools and flags may appear in production helpers only inside compat.sh
# (which carries the macOS fallbacks), and the test scripts take the forms listed below from
# scripts/lib-portable.sh. Comment-only lines are ignored. Called from validate.sh.
# A lint of known forms, not a proof: only a run of validate.sh on a Mac shows the tests pass there.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"

# command position: line start, after ; & | $( or if/then/else/do/!
CMD='(^|[;&|]|\$\(|\b(if|then|else|do|!)[[:space:]])[[:space:]]*'
PATTERN="${CMD}(timeout|gtimeout|flock|setsid)[[:space:]]|realpath -m|realpath --relative|date \+%s%|date -I|date -d|etimes|sha1sum|sha256sum|md5sum|sort -[a-zA-Z]*V|readlink -f|sed -i|spawn(Sync)?\('timeout'"

files=$(ls skills/*/scripts/* runner/run-phase.sh 2>/dev/null | grep -vE '/compat\.sh$|/merge-project-settings\.sh$|/(sonar-issues|beerfac_supabase-local-dev)/' || true)
hits=$(grep -nE "$PATTERN" $files /dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|//)' || true)
if [ -n "$hits" ]; then
  echo "check-portability: GNU-only usage outside compat.sh (use TIMEOUT_BIN, SETSID_BIN, lock_acquire, now_iso, now_ms, abspath, relpath, proc_age_seconds):" >&2
  echo "$hits" >&2
  exit 1
fi

# Test scripts: in-place sed (any flag spelling), checksum tools by name, stat -c, and a PATH narrowed to
# /usr/bin:/bin (it loses node on hosts that keep it elsewhere). test-portability.sh names them to shim them.
TEST_PATTERN='sed[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*(-[a-zA-Z]*i|--in-place)|(sha(1|256|512)|md5)sum|stat -c|/usr/bin:/bin'
tests=$(ls scripts/test-*.sh scripts/test-*.mjs scripts/fixtures/*/*.sh 2>/dev/null | grep -vE '/test-portability\.sh$' || true)
hits=$(grep -nE "$TEST_PATTERN" $tests /dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(#|//)' || true)
if [ -n "$hits" ]; then
  echo "check-portability: GNU-only usage in a test script (source scripts/lib-portable.sh: sed_i, SHA256SUM, mtime, path_without):" >&2
  echo "$hits" >&2
  exit 1
fi
echo "check-portability: ok"
