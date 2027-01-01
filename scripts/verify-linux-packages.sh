#!/usr/bin/env bash
# Native qualification only. Run on a Linux machine with FUSE and the system Flatpak runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d /var/tmp/a3wb-packages.XXXXXXXX)
mount_pid=
unmount_image() {
  if [[ -n "$mount_pid" ]]; then
    kill "$mount_pid" 2>/dev/null || true
    wait "$mount_pid" || true
    mount_pid=
  fi
}
cleanup() {
  unmount_image
  rm -rf -- "$tmp"
}
trap cleanup EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export XDG_DATA_HOME="$tmp/data" FLATPAK_USER_DIR="$tmp/flatpak"
export SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software
mkdir "$HOME" "$tmp/project" "$tmp/private"
cp core/project/starter.sqm "$tmp/project/mission.sqm"
cp core/project/starter.sqm "$tmp/private/mission.sqm"
cd "$tmp"
app="$root/dist/a3-workbench-linux-x86_64.AppImage"
"$app" --appimage-mount >mount.log &
mount_pid=$!
for _ in {1..100}; do
  if [[ -s mount.log ]]; then break; fi
  sleep .1
done
read -r mount_dir <mount.log
[[ -d "$mount_dir/bin" ]]
findmnt --target "$mount_dir" -n -o FSTYPE | grep -E '^fuse[.]'
cmp "$root/LEGAL.md" "$mount_dir/bin/LEGAL.md"
"$mount_dir/bin/a3wb" inspect project/mission.sqm
unmount_image
timeout 30 "$app" --smoke-test project/mission.sqm
timeout 30 "$app" --texture-smoke

id=io.github.a3_workbench.Workbench
flatpak --user install --noninteractive --no-deps --no-related --bundle "$root/dist/a3-workbench-linux-x86_64.flatpak"
location=$(flatpak --user info --show-location "$id")
cmp "$root/LEGAL.md" "$location/files/bin/LEGAL.md"
runtime=(timeout 30 flatpak run --user --env=SDL_VIDEO_DRIVER=dummy --env=SDL_RENDER_DRIVER=software --filesystem="$tmp/project:ro")
"${runtime[@]}" --command=a3wb "$id" inspect "$tmp/project/mission.sqm"
# shellcheck disable=SC2016 # The sandbox shell receives the two paths as positional arguments.
"${runtime[@]}" --command=sh "$id" -ec 'test -r "$1" && test ! -w "$1" && test ! -r "$2"' check "$tmp/project/mission.sqm" "$tmp/private/mission.sqm"
"${runtime[@]}" "$id" --smoke-test "$tmp/project/mission.sqm"
"${runtime[@]}" "$id" --texture-smoke
echo "AppImage mount, Flatpak permissions and editor checks passed"
