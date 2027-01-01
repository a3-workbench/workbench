#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
linux | windows) target=$1 ;;
*)
  echo "Usage: $0 linux|windows" >&2; exit 2
  ;;
esac
cd "$(dirname "$0")/.."
image=localhost/a3wb-build
podman build --layers -t "$image" containers
mkdir -p "dist/$target"
# Stream only the source directories, without binding the checkout or Git credentials.
tar cf - apps core scripts |
  podman run -i --rm --network=none --userns=keep-id --cap-drop=all \
    --security-opt=no-new-privileges -w /tmp "$image" \
    bash -ec 'tar xf -; bash scripts/compile.sh "$1" >&2; tar -C out -cf - .' build "$target" |
  tar -C "dist/$target" --no-same-owner -xf -
