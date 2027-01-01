#!/usr/bin/env bash
# Run inside the build container using scripts/build.sh.
set -euo pipefail
mkdir out
odin check apps/cli -vet -warnings-as-errors
odin check apps/desktop -vet -warnings-as-errors
cp /opt/odin/LICENSE out/LICENSE-Odin.txt
shopt -s globstar nullglob
for package in core/**/; do
  sources=("$package"*.odin)
  if ((${#sources[@]})) && grep -Eq '@\([^)]*\btest\b' "${sources[@]}"; then
    odin test "${package%/}" -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true
  fi
done
shopt -u globstar nullglob

odin build apps/cli -out:a3wb
mkdir -p "sample mission.VR" sample/.hemtt addon
touch "sample mission.VR/mission.sqm" sample/.hemtt/project.toml addon/config.cpp
[[ $(./a3wb inspect "sample mission.VR") == Mission ]]
[[ $(./a3wb inspect sample) == HEMTT ]]
[[ $(./a3wb inspect addon) == Addon ]]
status=0
./a3wb inspect missing >/dev/null || status=$?
[[ $status == 1 ]]

# Synthetic PBO with properties, one empty file and a three-byte script.
{
  printf '\0sreV'
  head -c 16 /dev/zero
  printf 'prefix\0sample\0\0config.cpp'
  head -c 21 /dev/zero
  printf 'scripts\\init.sqf'
  head -c 17 /dev/zero
  printf '\003'
  head -c 24 /dev/zero
  printf '//x'
} >sample.pbo
listing=$(./a3wb list sample.pbo)
[[ $listing == $'config.cpp\nscripts\\init.sqf' ]]
head -c -1 sample.pbo >truncated.pbo
status=0
./a3wb list truncated.pbo >partial.txt 2>diagnostic.txt || status=$?
[[ $status == 1 && ! -s partial.txt ]]
grep -q 'truncated PBO payload' diagnostic.txt

if [[ $1 == linux ]]; then
  odin test apps/desktop -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true
  mv a3wb out/
  python3 scripts/test-mcp.py out/a3wb
  cp /usr/lib/x86_64-linux-gnu/libSDL3.so.0 out/
  cp /usr/share/doc/libsdl3-0/copyright out/LICENSE-SDL3.txt
  # shellcheck disable=SC2016 # Pass literal $ORIGIN through the linker.
  odin build apps/desktop -o:speed -out:out/a3-workbench -extra-linker-flags:'-Wl,-rpath,\$ORIGIN'
  ldd out/a3-workbench | grep 'SDL3.*out/libSDL3'
  SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software out/a3-workbench --smoke-test
  bash scripts/smoke.sh
  SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software out/a3-workbench --texture-smoke
  SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software out/a3-workbench --dialog-smoke panel.a3dialog
  test -s panel.hpp
else
  sdl=/opt/sdl/x86_64-w64-mingw32
  cp "$sdl/bin/SDL3.dll" out/
  cp /opt/sdl/LICENSE.txt out/LICENSE-SDL3.txt
  build_windows() {
    local app=$1 name=$2
    shift 2
    odin build "apps/$app" -o:speed -target:windows_amd64 -build-mode:obj -use-single-module -out:"$name.obj"
    # Odin emits wmain and uses the MSVC spelling for MinGW's stack probe.
    x86_64-w64-mingw32-gcc "$name.obj" -o "out/$name.exe" -municode \
      -Wl,-u,___chkstk_ms,--defsym,__chkstk=___chkstk_ms,--no-insert-timestamp \
      -lntdll -lbcrypt "$@"
  }
  build_windows cli a3wb
  echo '1 ICON "apps/desktop/art/workbench.ico"' >icon.rc
  x86_64-w64-mingw32-windres icon.rc -O coff -o icon.o
  build_windows desktop a3-workbench -mwindows icon.o -lsynchronization -L"$sdl/lib" -lSDL3
  x86_64-w64-mingw32-objdump -p out/a3-workbench.exe | grep 'DLL Name: SDL3.dll'
fi
cp apps/desktop/art/workbench.svg out/
cp apps/desktop/art/LICENSE-*.txt out/
