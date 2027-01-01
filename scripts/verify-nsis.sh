#!/usr/bin/env bash
# Exercise the Windows artifacts locally without accessing Steam or local profiles.
set -euo pipefail
cd "$(dirname "$0")/.."
wine=${1:?Pass the absolute path to the files directory of a local Proton installation}
[[ "$wine" = /* && -x "$wine/bin/wine" ]] || {
  echo "Expected an absolute directory containing bin/wine" >&2
  exit 2
}
podman build -f containers/Display.Containerfile -t localhost/a3wb-display containers
tar cf - scripts/test-nsis.sh core/project/starter.sqm dist/a3-workbench-windows-x86_64{.zip,-setup.exe} |
  podman run --rm --network=none --userns=keep-id --cap-drop=all \
    --security-opt=no-new-privileges -i -w /tmp -v "$wine:/wine:ro" localhost/a3wb-display \
    bash -ec 'tar xf -; timeout -k 5 180 xvfb-run -a bash scripts/test-nsis.sh'
