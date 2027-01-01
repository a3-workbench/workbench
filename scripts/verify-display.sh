#!/usr/bin/env bash
# Run after make linux. No desktop socket, GPU, profile or game data is shared.
set -euo pipefail
cd "$(dirname "$0")/.."
podman build -f containers/Display.Containerfile -t localhost/a3wb-display containers
tar cf - scripts/test-display.sh dist/linux/{a3-workbench,a3wb,libSDL3.so.0} |
  podman run --rm --network=none --userns=keep-id --cap-drop=all \
    --security-opt=no-new-privileges -i -w /tmp localhost/a3wb-display \
    bash -ec 'tar xf -; timeout --verbose -k 5 180 xvfb-run -a -s "-screen 0 1600x1000x24" bash scripts/test-display.sh'
