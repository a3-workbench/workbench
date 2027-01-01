#!/usr/bin/env bash
set -euo pipefail
podman build --layers --pull=never -t localhost/a3wb-blender-test -f containers/Blender.Containerfile containers
tar cf - dist/linux/a3wb scripts/test-model.sh |
  podman run -i --rm --network=none --userns=keep-id --cap-drop=all --security-opt=no-new-privileges \
    -w /tmp localhost/a3wb-blender-test bash -ec 'tar xf -; bash scripts/test-model.sh dist/linux/a3wb'
