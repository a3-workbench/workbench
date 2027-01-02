#!/usr/bin/env bash
# Offline integration test. Supply the base game Addons directory, not the game executable.
set -euo pipefail
addons=${1:-${A3WB_TEST_ALTIS:-}}
if [[ ! -f "$addons/map_altis.pbo" ]]; then
  echo "Usage: $0 '/path/to/Arma 3/Addons'" >&2
  exit 2
fi
addons=$(realpath "$addons")
cd "$(dirname "$0")/.."
tar cf - apps core |
  podman run -i --rm --network=none --userns=keep-id --cap-drop=all \
    --security-opt=no-new-privileges --pull=never -w /tmp \
    -e A3WB_PROFILE="${A3WB_PROFILE:-0}" \
    -e SDL_VIDEO_DRIVER=dummy -e SDL_RENDER_DRIVER=software \
    -v "$addons:/game/Addons:ro" -e A3WB_TEST_ALTIS=/game/Addons -e A3WB_TEST_STRATIS=/game/Addons \
    localhost/a3wb-build bash -ec 'tar xf -
    odin test core/terrain -vet -warnings-as-errors -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true
    odin test apps/desktop -o:speed -vet -warnings-as-errors -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true'
