#!/usr/bin/env bash
set -euo pipefail
target=${1:?linux or windows}
[[ $target == linux || $target == windows ]]
image=localhost/a3wb-package
podman build -t "$image" -f containers/Packaging.Containerfile containers
tar cf - packaging scripts/make-installers.sh "dist/a3-workbench-$target-x86_64.zip" |
  podman run -i --rm --network=none --userns=keep-id --cap-drop=all --security-opt=no-new-privileges -w /tmp "$image" \
    bash -ec 'tar xf -; bash scripts/make-installers.sh "$1" >&2; tar -cf - a3-workbench-*' build "$target" |
  tar -C dist --no-same-owner -xf -
