#!/usr/bin/env bash
# Invoked under Xvfb inside an isolated Podman container.
set -euo pipefail
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR
export HOME="$XDG_RUNTIME_DIR" SDL_RENDER_DRIVER=software LIBGL_ALWAYS_SOFTWARE=1
export WAYLAND_DISPLAY=wltest
weston --backend=headless --socket="$WAYLAND_DISPLAY" --idle-time=0 >weston.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for _ in {1..50}; do
  if [[ -S $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY ]]; then break; fi
  sleep .2
done
[[ -S $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY ]] || {
  tail -16 weston.log; exit 1
}
dist/linux/a3wb new mission Landing .
for driver in x11 wayland; do
  export SDL_VIDEO_DRIVER="$driver"
  mkdir "$driver"
  echo "Testing SDL with $driver"
  timeout 15 dist/linux/a3-workbench --smoke-test
  timeout 15 dist/linux/a3-workbench --texture-smoke
  timeout 15 dist/linux/a3-workbench --dialog-smoke "$driver/test.a3dialog"
  test -s "$driver/test.hpp"
  timeout 15 dist/linux/a3-workbench --smoke-test Landing.Altis/mission.sqm
done
cmp x11/test.hpp wayland/test.hpp
