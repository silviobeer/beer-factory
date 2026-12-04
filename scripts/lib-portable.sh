# shellcheck shell=bash
# Source from a test script: the GNU conveniences the tests lean on, in a form that also runs on a
# BSD userland (macOS). Production helpers use skills/beerfac_5_implementing/scripts/compat.sh instead.
# scripts/check-portability.sh rejects the GNU-only forms these helpers replace.

# sed_i <script> <file>… — edit each file in place (GNU and BSD `sed -i` disagree on its argument).
# Fails with sed's status; keeps the file's mode. Keep the script POSIX: a newline in a replacement
# is backslash-newline (never \n), a group closes with `;}`, the first match is `1,/re/` (never `0,/re/`).
sed_i() {
  local script="$1" file tmp
  shift
  for file in "$@"; do
    tmp="$(mktemp)" || return
    if sed "$script" "$file" >"$tmp" && cat "$tmp" >"$file"; then rm -f "$tmp"; else rm -f "$tmp"; return 1; fi
  done
}

# SHA256SUM: sha256sum where it exists, else shasum (macOS ships sha256sum only on newer releases).
# Use as: "${SHA256SUM[@]}" file…  ·  … | xargs -r "${SHA256SUM[@]}"  ·  "${SHA256SUM[@]}" -c --quiet list
if command -v sha256sum >/dev/null 2>&1; then SHA256SUM=(sha256sum); else SHA256SUM=(shasum -a 256); fi

# mtime <file> — modification time in epoch seconds (GNU `stat -c %Y`, BSD `stat -f %m`).
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1"; }

# path_without <mirror-root> <command>… — a PATH for a test that must not see a host install of the
# <command>s: the running bash's dir first (macOS /bin/bash is 3.2), then the dirs of node, git and jq,
# then /usr/bin:/bin. A dir that holds a <command> is replaced by a mirror of symlinks without it under
# <mirror-root> (Homebrew keeps every tool, the unwanted one included, beside bash).
path_without() {
  local root="$1" dir tool cmd hidden out="" seen=":" n=0
  shift
  for dir in "$(dirname "$BASH")" "$(dirname "$(command -v node)")" "$(dirname "$(command -v git)")" "$(dirname "$(command -v jq)")" /usr/bin /bin; do
    case "$seen" in *":$dir:"*) continue ;; esac
    seen="$seen$dir:"
    hidden=false
    for cmd in "$@"; do [ ! -e "$dir/$cmd" ] || hidden=true; done
    if "$hidden"; then
      n=$((n + 1)); mkdir -p "$root/path-$n" || return
      for tool in "$dir"/*; do
        case " $* " in *" ${tool##*/} "*) ;; *) ln -sf "$tool" "$root/path-$n/${tool##*/}" || return ;; esac
      done
      dir="$root/path-$n"
    fi
    out="${out:+$out:}$dir"
  done
  printf '%s\n' "$out"
}
