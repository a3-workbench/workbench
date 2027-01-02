#!/usr/bin/env bash
# Supply the installed game directory. The optional second argument is a
# Workshop content root. Expose only those two inputs to the offline tests.
set -euo pipefail
if [[ $# -lt 1 || ! -f "$1/Addons/map_altis.pbo" ]]; then
  echo "Usage: $0 '/path/to/Arma 3' ['/path/to/workshop/content/107410']" >&2
  exit 2
fi
mounts=(-v "$(realpath "$1"):/steamapps/common/Arma 3:ro")
if [[ -n ${2:-} ]]; then
  [[ -d "$2" ]] || exit 2
  mounts+=(-v "$(realpath "$2"):/steamapps/workshop/content/107410:ro")
fi
cd "$(dirname "$0")/.."
addons="/steamapps/common/Arma 3/Addons"
tar cf - apps core |
  podman run -i --rm --network=none --userns=keep-id --cap-drop=all \
    --security-opt=no-new-privileges --pull=never -w /tmp "${mounts[@]}" \
    -e SDL_VIDEO_DRIVER=dummy -e SDL_RENDER_DRIVER=software \
    -e A3WB_TEST_WORLDS="$addons" -e A3WB_TEST_ALTIS="$addons" \
    -e A3WB_TEST_WORLD_NAMES="${A3WB_TEST_WORLD_NAMES:-Altis Stratis Enoch Malden Tanoa VR}" \
    localhost/a3wb-build bash -ec 'tar xf -
    for package in core/terrain core/mcp apps/desktop; do
      odin test "$package" -o:speed -vet -warnings-as-errors -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true
    done'
