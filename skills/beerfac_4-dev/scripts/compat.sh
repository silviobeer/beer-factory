# compat.sh — portable primitives for GNU/Linux and macOS (BSD) userlands, sourced (not run).
# The only place in the helpers that may name GNU-only tools (timeout, flock, setsid,
# realpath -m, date %N/-I, ps etimes); scripts/check-portability.sh enforces it.
# Every function prefers the GNU tool when it works, so Linux behaviour is unchanged.
# Needs bash >= 4.4 (macOS: `brew install bash`) and node (already a framework prerequisite).

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
  echo "bash >= 4.4 required (found $BASH_VERSION). macOS: brew install bash, and put it before /bin on PATH." >&2
  exit 1
fi

# Epoch milliseconds. BSD date prints a literal "3N", so fall back to node.
now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  case "$ms" in ''|*[!0-9]*) ms="$(node -p 'Date.now()')" ;; esac
  echo "$ms"
}

# ISO-8601 with a +HH:MM offset, identical to GNU `date -Iseconds` (BSD %z has no colon).
now_iso() { date +%Y-%m-%dT%H:%M:%S%z | sed -E 's/([0-9]{2})$/:\1/'; }

# realpath -m (non-existing paths allowed) and realpath -m --relative-to.
if realpath -m / >/dev/null 2>&1; then
  abspath() { realpath -m -- "$1"; }
  relpath() { realpath -m --relative-to="$1" -- "$2"; }
else
  abspath() { # resolve the deepest existing ancestor physically (cd -P), then normalise the rest
    local p="$1" rest=""
    case "$p" in /*) ;; *) p="$PWD/$p" ;; esac
    while [ ! -d "$p" ]; do rest="/${p##*/}$rest"; p="${p%/*}"; [ -n "$p" ] || p=/; done
    node -p 'require("path").resolve(process.argv[1])' "$(cd -P "$p" && pwd)$rest"
  }
  relpath() { node -p 'require("path").relative(process.argv[1], process.argv[2]) || "."' "$(abspath "$1")" "$(abspath "$2")"; }
fi

# timeout: GNU timeout, then coreutils' gtimeout, else a perl shim with GNU semantics
# (--foreground, --kill-after=Ns, exit 124 on timeout). Use as: "${TIMEOUT_BIN[@]}" [opts] <secs> cmd…
# Without --foreground the command runs in the shim's own process group (shim = group leader),
# so `kill -- -$pid` of a backgrounded call reaches the whole tree, as with GNU timeout.
if command -v timeout >/dev/null 2>&1; then TIMEOUT_BIN=(timeout)
elif command -v gtimeout >/dev/null 2>&1; then TIMEOUT_BIN=(gtimeout)
else
  # debt: seconds only (no m/h suffix, no fractions); extend if a caller needs them.
  TIMEOUT_BIN=(perl -e '
    use POSIX qw(:sys_wait_h); no warnings "exec";
    my ($fg, $ka) = (0, 0);
    while (@ARGV && $ARGV[0] =~ /^--/) {
      my $o = shift @ARGV;
      if ($o eq "--foreground") { $fg = 1 } elsif ($o =~ /^--kill-after=(\d+)s?$/) { $ka = $1 }
    }
    my $secs = shift @ARGV; $secs =~ s/s$//;
    setpgrp(0, 0) unless $fg;
    my $pid = fork(); defined $pid or die "timeout: fork: $!\n";
    if (!$pid) { exec @ARGV or do { print STDERR "timeout: $ARGV[0]: $!\n"; POSIX::_exit($!{ENOENT} ? 127 : 126) } }
    my ($timed_out, $target) = (0, $fg ? $pid : -$$);
    $SIG{ALRM} = sub {
      if (!$timed_out) { $timed_out = 1; local $SIG{TERM} = "IGNORE"; kill "TERM", $target; alarm($ka) if $ka }
      else { kill "KILL", $target }
    };
    $SIG{$_} = sub { local $SIG{$_[0]} = "IGNORE"; kill $_[0], $target } for qw(TERM INT HUP);
    alarm $secs;
    my $r; do { $r = waitpid($pid, 0) } while ($r == -1 && $!{EINTR});
    my $st = $?;
    exit 124 if $timed_out;
    exit(WIFEXITED($st) ? WEXITSTATUS($st) : 128 + WTERMSIG($st));
  ' --)
fi

# setsid: new session so `kill -- -$pid` reaches the whole tree. perl's exec keeps the pid.
# Use as: "${SETSID_BIN[@]}" cmd… &   (empty = plain background, SETSID_GROUP=false: kill the pid only)
SETSID_GROUP=true
if command -v setsid >/dev/null 2>&1; then SETSID_BIN=(setsid)
elif command -v perl >/dev/null 2>&1; then SETSID_BIN=(perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or die "setsid: $ARGV[0]: $!\n"' --)
else SETSID_BIN=(); SETSID_GROUP=false
fi

# Seconds since a process started: GNU etimes, else parse etime ([[dd-]hh:]mm:ss). Empty if unknown.
proc_age_seconds() {
  local v
  v="$(ps -p "$1" -o etimes= 2>/dev/null | tr -d ' ')"
  case "$v" in ''|*[!0-9]*)
    v="$(ps -p "$1" -o etime= 2>/dev/null | tr -d ' ' | awk -F'[-:]' '
      NF == 2 { print $1 * 60 + $2 }
      NF == 3 { print ($1 * 60 + $2) * 60 + $3 }
      NF == 4 { print (($1 * 24 + $2) * 60 + $3) * 60 + $4 }')" ;;
  esac
  echo "$v"
}

# lock_acquire <fd> <shared|exclusive> <timeout-seconds|0 = try once> <file>
# Held until the process exits. 0 acquired · 1 timed out · 2 cannot open the lock.
# With flock: the kernel lock on <fd>. Without it (stock macOS): a mkdir lock "<file>.d" that is
# always exclusive (a shared request degrades to exclusive: safe, slower), stale when the owner pid is dead.
lock_acquire() {
  local fd="$1" mode="$2" secs="$3" file="$4" dir deadline owner
  if command -v flock >/dev/null 2>&1; then
    eval "exec $fd>>\"\$file\"" 2>/dev/null || return 2
    if [ "$secs" -eq 0 ]; then flock "--$mode" -n "$fd"; else flock "--$mode" -w "$secs" "$fd"; fi
    return
  fi
  # debt: two waiters can both reap one stale lock and both acquire; flock (brew install flock) has no such race.
  : >>"$file" || return 2 # keep the lock file itself present, as flock would
  dir="$file.d"; deadline=$((SECONDS + secs))
  while ! mkdir "$dir" 2>/dev/null; do
    owner="$(cat "$dir/pid" 2>/dev/null)"
    if [ "${COMPAT_LOCK_NO_REAP:-0}" != 1 ] && [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; then rm -rf "$dir"; continue; fi
    [ "$SECONDS" -lt "$deadline" ] || return 1
    sleep 0.2
  done
  echo "$BASHPID" >"$dir/pid"
  _COMPAT_LOCK_DIRS+=("$dir")
  if [ -z "$_COMPAT_TRAPPED" ]; then # chain onto an existing EXIT trap (trap -p prints it already single-quote-escaped)
    owner="$(trap -p EXIT | sed -E "s/^trap -- '(.*)' EXIT$/\1/")"
    eval "trap -- '${owner:+$owner; }_compat_unlock' EXIT"
    _COMPAT_TRAPPED=1
  fi
}
_COMPAT_LOCK_DIRS=() _COMPAT_TRAPPED=
_compat_unlock() { local d; for d in ${_COMPAT_LOCK_DIRS[@]+"${_COMPAT_LOCK_DIRS[@]}"}; do rm -rf "$d"; done; }

# macOS headroom in MiB: (free + inactive + speculative) pages x page size from vm_stat. No PSI counterpart on macOS.
vm_stat_available_mb() {
  local out
  if [[ -n "${FACTORY_VMSTAT_FILE:-}" ]]; then out=$(cat "$FACTORY_VMSTAT_FILE") || return 1; else out=$(vm_stat 2>/dev/null) || return 1; fi
  awk '/page size of/ {for(i=1;i<=NF;i++) if($i=="of") ps=$(i+1)} /^Pages (free|inactive|speculative):/ {gsub(/\./,"",$NF); n+=$NF} END {if (ps>0 && n>0) print int(n*ps/1048576); else exit 1}' <<<"$out"
}

# Stat uid + octal mode format (GNU vs BSD), probed once at source time.
if stat -c '%u %a' / >/dev/null 2>&1; then _COMPAT_STAT_FMT=(-c '%u %a'); else _COMPAT_STAT_FMT=(-f '%u %Lp'); fi

_resource_path_safe() { # <d|f> <path>: real (non-symlink) dir/file owned by current uid with no group/other perms
  local kind="$1" p="$2" u m
  [[ ! -L "$p" ]] || return 1
  if [[ "$kind" == d ]]; then [[ -d "$p" ]] || return 1; else [[ -f "$p" ]] || return 1; fi
  read -r u m < <(stat "${_COMPAT_STAT_FMT[@]}" "$p" 2>/dev/null) || return 1
  [[ "$u" == "$UID" && "$m" =~ ^[0-7]+$ && $((8#$m & 077)) -eq 0 ]]
}

# Memory headroom in MiB: MemAvailable, capped by a cgroup v2 limit (Linux), or vm_stat (macOS). The *_FILE/_DIR overrides let tests mock telemetry.
available_mem_mb() {
  local meminfo="${FACTORY_MEMINFO_FILE:-/proc/meminfo}" key kb rest max cur dir root group avail
  if [[ -n "${FACTORY_VMSTAT_FILE:-}" || ! -r "$meminfo" ]]; then vm_stat_available_mb; return; fi
  kb=""
  while read -r key rest; do
    if [[ "$key" == "MemAvailable:" ]]; then kb="${rest%% *}"; break; fi
  done <"$meminfo"
  [[ "$kb" =~ ^[0-9]+$ ]] || return 1
  avail=$((kb / 1024))
  root="${FACTORY_CGROUP_DIR:-${FACTORY_CGROUP_MOUNT:-/sys/fs/cgroup}}"
  while [[ "$root" != / && "$root" == */ ]]; do root="${root%/}"; done
  if [[ "$root" == *'/..'* || "$root" != /* ]]; then root=$(abspath "$root") || return 1; fi
  dir="$root"
  if [[ -z "${FACTORY_CGROUP_DIR:-}" && -r "${FACTORY_SELF_CGROUP_FILE:-/proc/self/cgroup}" ]]; then
    group=""
    while IFS=: read -r _id _ctrl _path; do
      if [[ "$_id" == "0" && -z "$_ctrl" ]]; then group="$_path"; break; fi
    done <"${FACTORY_SELF_CGROUP_FILE:-/proc/self/cgroup}"
    case "$group" in /*) [[ "$group" == *'/../'* || "$group" == */.. ]] || { dir="${root%/}${group%/}"; dir="${dir:-/}"; } ;; esac
  fi
  while :; do
    if [[ -r "$dir/memory.max" && -r "$dir/memory.current" ]]; then
      read -r max <"$dir/memory.max" 2>/dev/null || max=""
      read -r cur <"$dir/memory.current" 2>/dev/null || cur=""
      if [[ "$max" =~ ^[0-9]+$ && "$cur" =~ ^[0-9]+$ && $(( (max - cur) / 1048576 )) -lt "$avail" ]]; then avail=$(( (max - cur) / 1048576 )); fi
    fi
    [[ "$dir" != "$root" && "$dir" != / ]] || break
    dir=${dir%/*}; dir=${dir:-/}
    [[ "$dir" == "$root" || "$dir" == "${root%/}/"* ]] || break
  done
  echo "$avail"
}

# Pressure-stall "full avg10" of the memory resource (whole percent); empty without PSI.
memory_psi_full() {
  local psi_file="${FACTORY_PSI_FILE:-/proc/pressure/memory}" line tok v
  [[ -r "$psi_file" ]] || return 0
  while read -r line; do
    case "$line" in
      full\ *)
        for tok in $line; do
          case "$tok" in avg10=*) v="${tok#avg10=}"; echo "${v%%.*}"; return 0 ;; esac
        done ;;
    esac
  done <"$psi_file"
  return 0
}

_resource_owner_identity() {
  local state identity
  read -r state identity < <(LC_ALL=C TZ=UTC ps -p "$1" -o stat= -o lstart= 2>/dev/null)
  [[ -n "$identity" && "$state" != Z* ]] || return 1
  printf '%s\n' "$identity"
}

# Descendants share a private random receipt tied to the live guard's process identity, never its lock descriptor.
resource_lease_held() {
  local owner="${FACTORY_RESOURCE_LOCK_OWNER:-}" lease="${FACTORY_RESOURCE_LEASE_FILE:-}" identity
  local dir="${FACTORY_RESOURCE_LOCK_DIR:-${TMPDIR:-/tmp}/factory-resources-${UID}}"
  [[ "${FACTORY_RESOURCE_ACTIVE:-}" == 1 && "$owner" =~ ^[1-9][0-9]*$ && "$lease" == "$dir"/lease.* && "${lease#"$dir"/}" != */* && -f "$lease" ]] || return 1
  _resource_path_safe d "$dir" && _resource_path_safe f "$lease" || return 1
  identity=$(_resource_owner_identity "$owner") || return 1
  [[ -n "$identity" && "$(<"$lease")" == "$(printf '%s\n' "$owner" "$identity" "${FACTORY_RESOURCE_LOCK_FILE:-}")" ]]
}

# Called only by resource_run's signal traps; child is its owned process-group leader.
_resource_cancel() {
  local code="$1" until
  trap '' TERM INT HUP
  if [[ -n "$child" ]]; then
    kill -TERM -- "-$child" 2>/dev/null || true
    until=$((SECONDS + 2))
    while kill -0 -- "-$child" 2>/dev/null && [[ "$SECONDS" -lt "$until" ]]; do sleep 0.1; done
    kill -KILL -- "-$child" 2>/dev/null || true
    wait "$child" 2>/dev/null || true
  fi
  exit "$code"
}

# resource_run CONFIG LABEL command args… — one host slot for a heavy process tree.
# Missing config uses defaults; missing telemetry warns (never invents an OOM diagnosis).
# Nested calls share the outer slot. Limits cover participating commands, not unrelated processes.
resource_run() (
  local cfg="$1" label="$2" min psi_limit wait workers cap deadline avail psi problem slot rc child="" receipt="" identity
  shift 2
  if [[ -f "$cfg" ]]; then
    local parsed
    if ! parsed=$(jq -r '
      def whole: type=="number" and floor==. and .>=0;
      (if has("resources") then .resources else {} end) as $r |
      if ($r|type=="object") and
        ($r | keys - ["min_available_mb","max_memory_psi_full_avg10","wait_seconds","test_workers","max_parallel_commands"] | length==0) and
        all(["min_available_mb","max_memory_psi_full_avg10","wait_seconds"][]; . as $k | (($r|has($k)|not) or ($r[$k]|whole))) and
        all(["test_workers","max_parallel_commands"][]; . as $k | (($r|has($k)|not) or ($r[$k]|whole and .>0)))
      then [$r.min_available_mb // 1024,$r.max_memory_psi_full_avg10 // 20,$r.wait_seconds // 300,$r.test_workers // 0,$r.max_parallel_commands // 2]|@tsv
      else halt_error(1) end
    ' "$cfg" 2>/dev/null); then echo "invalid resources policy: $cfg" >&2; return 64; fi
    read -r min psi_limit wait workers cap <<<"$parsed"
  else
    min=1024 psi_limit=20 wait=300 workers=0 cap=2
  fi
  deadline=$((SECONDS + wait))
  local lockdir="${FACTORY_RESOURCE_LOCK_DIR:-${TMPDIR:-/tmp}/factory-resources-${UID}}"
  (umask 077; mkdir -p "$lockdir") || return 77
  _resource_path_safe d "$lockdir" || { echo "unsafe resource lock directory: $lockdir" >&2; return 77; }
  # Kernel locks release on exit; the portable mkdir fallback deliberately never reaps a racing owner.
  local COMPAT_LOCK_NO_REAP=1
  _COMPAT_LOCK_DIRS=(); _COMPAT_TRAPPED=1 # this scope installs the complete EXIT cleanup itself
  trap '[[ -z "$receipt" ]] || rm -f "$receipt"; _compat_unlock' EXIT
  trap '_resource_cancel 143' TERM
  trap '_resource_cancel 130' INT
  trap '_resource_cancel 129' HUP
  while :; do
    problem=""
    if avail=$(available_mem_mb); then
      [[ "$avail" -ge "$min" ]] || problem="MemAvailable ${avail} MiB < ${min} MiB"
      psi=$(memory_psi_full); psi=${psi:-0}
      [[ "$psi" -le "$psi_limit" ]] || problem="memory PSI full avg10=${psi} > ${psi_limit}"
    else
      echo "resource telemetry unavailable before ${label}; continuing with command capacity guard" >&2
    fi
    if [[ -z "$problem" ]]; then
      [[ "${FACTORY_RESOURCE_CHECK_ONLY:-}" != 1 ]] || return 0
      if resource_lease_held; then "$@"; return; fi
      for ((slot=1; slot<=cap; slot++)); do
        if lock_acquire 19 exclusive 0 "$lockdir/slot-$slot"; then
          export FACTORY_RESOURCE_ACTIVE=1 FACTORY_RESOURCE_LOCK_FILE="$lockdir/slot-$slot" FACTORY_RESOURCE_LOCK_OWNER="$BASHPID"
          identity=$(_resource_owner_identity "$FACTORY_RESOURCE_LOCK_OWNER") || return 77
          [[ -n "$identity" ]] || return 77
          receipt=$(mktemp "$lockdir/lease.XXXXXX") || return 77
          printf '%s\n' "$FACTORY_RESOURCE_LOCK_OWNER" "$identity" "$FACTORY_RESOURCE_LOCK_FILE" >"$receipt" || return 77
          export FACTORY_RESOURCE_LEASE_FILE="$receipt"
          if [[ "$workers" -gt 0 ]]; then export VITEST_MAX_WORKERS="${VITEST_MAX_WORKERS:-$workers}"; fi
          # Job control gives external commands and shell functions an owned group; disable notifications before waiting.
          set -m
          (exec 19>&-; set +m; "$@") <&0 & child=$!
          set +m
          rc=0; wait "$child" || rc=$?; child=""
          return "$rc"
        fi
        exec 19>&-
      done
      problem="shared command capacity ${cap} exhausted"
    fi
    if [[ "$SECONDS" -ge "$deadline" ]]; then echo "host resource pressure before ${label}: ${problem}; command not started" >&2; return 77; fi
    echo "waiting before ${label}: ${problem}" >&2
    [[ -z "${FACTORY_RESOURCE_HEARTBEAT_FILE:-}" ]] || date +%s >"$FACTORY_RESOURCE_HEARTBEAT_FILE" || return 77
    sleep 0.2
  done
)

# Admission only for orchestrators: do not occupy a child-command slot.
resource_check() ( FACTORY_RESOURCE_CHECK_ONLY=1 resource_run "$1" "$2" true; )

# --- repository host (forge) -----------------------------------------------------------------
# One interface over GitHub (gh) and GitLab (glab) for the delivery gates, the post-merge cleanup
# and the preflight. The factory keeps the name PR for a GitHub pull request and a GitLab merge
# request alike; a PR's state is normalised to the GitLab words opened | merged | closed | locked.
_COMPAT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# github | gitlab: FACTORY_FORGE (environment or the factory .env), else the host of `origin`
# (github.com → github, gitlab in the host name → gitlab), else whichever CLI is installed
# (gh first), else github.
forge_kind() {
  local kind="${FACTORY_FORGE:-}" cfg url
  if [ -z "$kind" ]; then
    for cfg in "$_COMPAT_DIR/factory-env.sh" "$_COMPAT_DIR/../../beerfac_factory/scripts/factory-env.sh"; do
      [ -f "$cfg" ] || continue
      kind="$(bash -c 'source "$1"; load_factory_env --raw; printf %s "${FACTORY_FORGE:-}"' _ "$cfg" 2>/dev/null || true)"
      break
    done
  fi
  case "$kind" in github|gitlab) echo "$kind"; return 0 ;; esac
  url="$(git remote get-url origin 2>/dev/null || true)"
  case "$url" in
    *github*) echo github; return 0 ;;
    *gitlab*) echo gitlab; return 0 ;;
  esac
  if command -v gh >/dev/null 2>&1; then echo github
  elif command -v glab >/dev/null 2>&1; then echo gitlab
  else echo github; fi
}
forge_cli() { case "$(forge_kind)" in github) echo gh ;; *) echo glab ;; esac; }
forge_pr_noun() { case "$(forge_kind)" in github) echo "pull request" ;; *) echo "merge request" ;; esac; }
forge_pr_ref() { case "$(forge_kind)" in github) echo "#$1" ;; *) echo "!$1" ;; esac; }
forge_auth_ok() { "$(forge_cli)" auth status >/dev/null 2>&1; }

# forge_pr_view <number>: {"sha": head commit, "state": opened|merged|closed|locked}
forge_pr_view() {
  case "$(forge_kind)" in
    github) gh pr view "$1" --json headRefOid,state \
      | jq '{sha: .headRefOid, state: ((.state | ascii_downcase) | if . == "open" then "opened" else . end)}' ;;
    *) glab mr view "$1" --output json | jq '{sha: (.sha // null), state: (.state // null)}' ;;
  esac
}

# forge_pr_create <source-branch> <target-branch> <title> <body-file>: prints "<number> <url>".
# The source branch is kept after the merge: the post-merge cleanup verifies the worktree against it.
forge_pr_create() {
  local out url
  case "$(forge_kind)" in
    github) out="$(gh pr create --head "$1" --base "$2" --title "$3" --body-file "$4")" ;;
    *) out="$(glab mr create --source-branch "$1" --target-branch "$2" --title "$3" --description "$(cat "$4")" --remove-source-branch=false --yes)" ;;
  esac
  url="$(grep -Eo 'https?://[^[:space:]]+/(pull|merge_requests)/[0-9]+' <<<"$out" | tail -n 1)"
  [ -n "$url" ] || { echo "forge_pr_create: no PR URL in the output: $out" >&2; return 1; }
  echo "${url##*/} $url"
}

# forge_pr_comments <number>: the PR's discussion, for humans and agents to read.
forge_pr_comments() {
  case "$(forge_kind)" in
    github) gh pr view "$1" --comments; gh api "repos/{owner}/{repo}/pulls/$1/comments" ;;
    *) glab mr view "$1" --comments; glab api "projects/:id/merge_requests/$1/discussions" ;;
  esac
}

# forge_runs <number> <head-sha>: the CI runs that verify <head-sha>, newest per source, as
# [{"id","source","status"}]. status vocabulary (GitLab's): created waiting_for_resource preparing
# pending running scheduled | success skipped | failed canceled manual. Empty list: nothing ran yet.
# GitHub: check runs of the head commit (Actions jobs and apps such as a review bot) plus commit
# statuses of external systems. GitLab: the MR's pipelines that ran on the head or on a
# merged-results commit with the head as a parent.
forge_runs() {
  local pr="$1" head="$2" all sha commit ours=" $2 " not_ours=" "
  case "$(forge_kind)" in
    github)
      local checks statuses
      checks="$(gh api --paginate "repos/{owner}/{repo}/commits/${head}/check-runs?per_page=100" --jq '.check_runs[]' 2>/dev/null | jq -s '.' 2>/dev/null)" || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; checks='[]'; }
      if [ "${FACTORY_DEV_STRICT_CI:-}" = 1 ]; then
        statuses="$(gh api --paginate "repos/{owner}/{repo}/commits/${head}/statuses?per_page=100" --jq '.[]' | jq -s 'flatten')" || return 1
      else
        statuses="$(gh api "repos/{owner}/{repo}/commits/${head}/status" --jq '.statuses' 2>/dev/null)" || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; statuses='[]'; }
      fi
      [ -n "$checks" ] || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; checks='[]'; }; [ -n "$statuses" ] || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; statuses='[]'; }
      jq -n --arg strict "${FACTORY_DEV_STRICT_CI:-}" --argjson c "$checks" --argjson s "$statuses" '
        ( [ $c[] | { id: .id, source: ("check:" + .name + (if $strict=="1" then ":" + (.app.id|tostring) else "" end)),
            status: (if .status != "completed" then (if .status == "queued" then "pending" else "running" end)
                     elif .conclusion == "success" or ($strict != "1" and .conclusion == "neutral") then "success"
                     elif .conclusion == "skipped" then "skipped"
                     elif .conclusion == "cancelled" then "canceled"
                     elif .conclusion == "action_required" then "manual"
                     else "failed" end) } ]
        + [ $s[] | { id: .id, source: ("status:" + .context),
            status: (if .state == "success" then "success" elif .state == "pending" then "pending" else "failed" end) } ] )
        | group_by(.source) | map(max_by(.id))' ;;
    *)
      all="$(glab api "projects/:id/merge_requests/${pr}/pipelines" 2>/dev/null)" || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; echo '[]'; return 0; }
      [ -n "$all" ] || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; echo '[]'; return 0; }
      for sha in $(jq -r '[.[].sha] | unique | .[]' <<<"$all"); do
        case "$ours$not_ours" in *" $sha "*) continue ;; esac
        commit="$(glab api "projects/:id/repository/commits/${sha}" 2>/dev/null)" || { [ "${FACTORY_DEV_STRICT_CI:-}" != 1 ] || return 1; continue; }
        if jq -e --arg h "$head" '(.parent_ids // []) | index($h) != null' <<<"$commit" >/dev/null; then ours="$ours$sha "; else not_ours="$not_ours$sha "; fi
      done
      jq --arg ours "$ours" '[.[] | select(.sha as $s | $ours | contains(" " + $s + " "))] | group_by(.source) | map(max_by(.id)) | map({id, source, status})' <<<"$all" ;;
  esac
}

# forge_failed_logs <number> <run-id> <head7>: verbatim tails of the failed jobs of one red run.
forge_failed_logs() {
  local pr="$1" run="$2" head7="$3" jobs job_id job_name
  case "$(forge_kind)" in
    github)
      echo "── failed check ${run} on ${head7} (last 200 log lines, verbatim) ──" >&2
      { gh api "repos/{owner}/{repo}/actions/jobs/${run}/logs" 2>/dev/null \
          || gh api "repos/{owner}/{repo}/check-runs/${run}" --jq '.output.title + "\n" + (.output.summary // "") + "\n" + (.output.text // "")' 2>/dev/null; } \
        | tail -n 200 >&2 || true ;;
    *)
      jobs="$(glab api "projects/:id/pipelines/${run}/jobs" 2>/dev/null || echo '[]')"
      while IFS=: read -r job_id job_name; do
        [ -n "$job_id" ] || continue
        echo "── failed job ${job_name} (${job_id}) of pipeline ${run} on ${head7} (last 200 log lines, verbatim) ──" >&2
        glab api "projects/:id/jobs/${job_id}/trace" 2>/dev/null | tail -n 200 >&2 || true
      done < <(jq -r '.[] | select(.status == "failed" and (.allow_failure | not)) | "\(.id):\(.name)"' <<<"$jobs") ;;
  esac
}
