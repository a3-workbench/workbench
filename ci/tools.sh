#!/usr/bin/env bash
# Verified Linux x86_64 developer tools, isolated from system packages.
set -euo pipefail
export PATH="$PWD/.tools:$PATH"

tool() (
  name=$1
  read -r _ digest path < <(awk -v key="$name" '$1 == key' ci/tools.lock)
  mkdir -p .tools
  if [[ -x .tools/$name && -f .tools/$name.$digest ]]; then return; fi
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL --retry 3 "https://github.com/$path" -o "$tmp/archive"
  echo "$digest  $tmp/archive" | sha256sum -c -
  case "$path" in
  *.tar.gz) tar -xzf "$tmp/archive" -C "$tmp" --wildcards "*/$name" 2>/dev/null || tar -xzf "$tmp/archive" -C "$tmp" "$name" ;;
  *.zip) unzip -q "$tmp/archive" "$name" -d "$tmp" ;;
  *) mv "$tmp/archive" "$tmp/$name" ;;
  esac
  install -m 755 "$(find "$tmp" -type f -name "$name" -print -quit)" ".tools/$name"
  touch ".tools/$name.$digest"
)
