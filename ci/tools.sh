#!/usr/bin/env bash
# Verified Linux x86_64 developer tools, isolated from system packages.
set -euo pipefail
export PATH="$PWD/.tools:$PATH"

tool() (
  name=$1
  read -r _ digest binary path < <(awk -v key="$name" '$1 == key' ci/tools.lock)
  mkdir -p .tools
  if [[ -x .tools/$name ]] && echo "$binary  .tools/$name" | sha256sum -c --status; then return; fi
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL --retry 3 "https://github.com/$path" -o "$tmp/archive"
  echo "$digest  $tmp/archive" | sha256sum -c -
  case "$path" in
  *.tar.gz) tar -xzf "$tmp/archive" -C "$tmp" --wildcards "*/$name" 2>/dev/null || tar -xzf "$tmp/archive" -C "$tmp" "$name" ;;
  *ols-x86_64-unknown-linux-gnu.zip) unzip -p "$tmp/archive" odinfmt-x86_64-unknown-linux-gnu >"$tmp/$name" ;;
  *.zip) unzip -q "$tmp/archive" "$name" -d "$tmp" ;;
  *) mv "$tmp/archive" "$tmp/$name" ;;
  esac
  executable=$(find "$tmp" -type f -name "$name" -print -quit)
  echo "$binary  $executable" | sha256sum -c -
  install -m 755 "$executable" ".tools/$name"
)
