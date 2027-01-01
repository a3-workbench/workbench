#!/usr/bin/env bash
# Run inside the build container using scripts/build.sh.
set -euo pipefail
mkdir out
cp /opt/odin/LICENSE out/LICENSE-Odin.txt
odin build apps/cli -out:a3wb
mkdir -p "sample mission.VR" sample/.hemtt addon
touch "sample mission.VR/mission.sqm" sample/.hemtt/project.toml addon/config.cpp
[[ $(./a3wb inspect "sample mission.VR") == Mission ]]
[[ $(./a3wb inspect sample) == HEMTT ]]
[[ $(./a3wb inspect addon) == Addon ]]
status=0
./a3wb inspect missing >/dev/null || status=$?
[[ $status == 1 ]]

if [[ $1 == linux ]]; then
  mv a3wb out/
  cp /usr/lib/x86_64-linux-gnu/libSDL3.so.0 out/
  cp /usr/share/doc/libsdl3-0/copyright out/LICENSE-SDL3.txt
  # shellcheck disable=SC2016 # Pass literal $ORIGIN through the linker.
  odin build apps/desktop -out:out/a3-workbench -extra-linker-flags:'-Wl,-rpath,\$ORIGIN'
  ldd out/a3-workbench | grep 'SDL3.*out/libSDL3'
  SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software out/a3-workbench --smoke-test
else
  sdl=/opt/sdl/x86_64-w64-mingw32
  cp "$sdl/bin/SDL3.dll" out/
  cp /opt/sdl/LICENSE.txt out/LICENSE-SDL3.txt
  build_windows() {
    local app=$1 name=$2
    shift 2
    odin build "apps/$app" -target:windows_amd64 -build-mode:obj -use-single-module -out:"$name.obj"
    # Odin emits wmain and uses the MSVC spelling for MinGW's stack probe.
    x86_64-w64-mingw32-gcc "$name.obj" -o "out/$name.exe" -municode \
      -Wl,-u,___chkstk_ms,--defsym,__chkstk=___chkstk_ms,--no-insert-timestamp \
      -lntdll -lbcrypt "$@"
  }
  build_windows cli a3wb
  build_windows desktop a3-workbench -mwindows -L"$sdl/lib" -lSDL3
  x86_64-w64-mingw32-objdump -p out/a3-workbench.exe | grep 'DLL Name: SDL3.dll'
fi
