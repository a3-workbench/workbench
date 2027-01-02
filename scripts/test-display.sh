#!/usr/bin/env bash
# Invoked under Xvfb inside an isolated Podman container.
set -euo pipefail
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR
export HOME="$XDG_RUNTIME_DIR" SDL_RENDER_DRIVER=software LIBGL_ALWAYS_SOFTWARE=1

check_editor() {
  local start=$SECONDS status
  echo "Testing $SDL_VIDEO_DRIVER $*"
  timeout --verbose -k 3 30 dist/linux/a3-workbench "$@" || {
    status=$?
    echo "::error::SDL $SDL_VIDEO_DRIVER $* exited $status after $((SECONDS - start)) seconds"
    if [[ $SDL_VIDEO_DRIVER == wayland ]]; then tail -30 weston.log; fi
    return "$status"
  }
  echo "Passed in $((SECONDS - start)) seconds"
}

check_driver() {
  export SDL_VIDEO_DRIVER=$1
  mkdir "$1"
  check_editor --smoke-test
  check_editor --texture-smoke
  check_editor --dialog-smoke "$1/test.a3dialog"
  test -s "$1/test.hpp"
  check_editor --smoke-test Landing.Altis/mission.sqm
}

dist/linux/a3wb new mission Landing .
check_driver x11

# Give every test window a visible surface. The desktop shell can obscure
# clients during startup and suspend their frame callbacks on slow runners.
export WAYLAND_DISPLAY=wltest
weston --no-config --backend=headless --renderer=pixman --shell=kiosk-shell.so --width=1440 --height=900 \
  --socket="$WAYLAND_DISPLAY" --idle-time=0 >weston.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for _ in {1..50}; do
  if ! kill -0 "$pid" 2>/dev/null; then
    tail -30 weston.log; exit 1
  fi
  if [[ -S $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY ]]; then break; fi
  sleep .2
done
[[ -S $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY ]] || {
  tail -30 weston.log; exit 1
}
unset DISPLAY
check_driver wayland
cmp x11/test.hpp wayland/test.hpp
