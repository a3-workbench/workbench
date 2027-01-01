#!/usr/bin/env bash
# Requires a locally built CLI and HEMTT beside it or on PATH.
set -euo pipefail
cli=${1:?Pass the a3wb executable}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src="$tmp/sample image.paa"
# One DXT1 block, red and blue endpoints with four distinct selector rows.
printf '\001\377\0\0\004\0\004\0\010\0\0\0\370\037\0\0\125\252\377\0\0\0\0\0\0' >"$src"
"$cli" texture "$src" "$tmp/original.png"
"$cli" texture "$tmp/original.png" "$tmp/flip.png" --flip-y
"$cli" texture "$tmp/flip.png" "$tmp/check.png" --flip-y
cmp "$tmp/original.png" "$tmp/check.png"
if cmp -s "$tmp/original.png" "$tmp/flip.png"; then exit 1; fi
"$cli" texture "$tmp/original.png" "$tmp/converted.paa" --resize 32 16
"$cli" texture "$tmp/converted.paa" "$tmp/alpha.paa" --flip-x --alpha 128
"$cli" texture "$tmp/alpha.paa" "$tmp/result.png"
# PNG dimensions are big-endian and DXT5 has signature 05 ff.
[[ $(od -An -tx1 -N2 "$tmp/alpha.paa" | tr -d ' ') == 05ff ]]
[[ $(od -An -tx1 -j16 -N8 "$tmp/result.png" | tr -d ' ') == 0000002000000010 ]]
reject() {
  local want=$1 status=0
  shift
  "$cli" texture "$@" 2>/dev/null || status=$?
  [[ $status == "$want" ]]
}
reject 1 "$src" "$tmp/check.png"
cmp "$tmp/original.png" "$tmp/check.png"
reject 1 "$src" "$tmp/bad.paa" --resize 7 4
reject 2 "$src" "$tmp/bad.paa" --alpha 256
reject 2 "$src" "$tmp/bad.paa" --alpha 9x
reject 2 "$src" "$tmp/bad.paa" --resize 0 16
reject 2 "$src" "$tmp/bad.paa" --resize 16
head -c 12 "$src" >"$tmp/cut.paa"
reject 1 "$tmp/cut.paa" "$tmp/bad.paa"
[[ ! -e "$tmp/bad.paa" ]]
