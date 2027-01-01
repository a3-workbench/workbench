#!/usr/bin/env bash
# Only for scripts/verify-nsis.sh, inside an isolated, disposable container.
set -euo pipefail
export HOME=/tmp/test-home WINEARCH=wow64 WINEDEBUG=-all WINEDLLOVERRIDES=mscoree,mshtml=d
export WINEPREFIX="$HOME/prefix" SDL_RENDER_DRIVER=software
mkdir "$HOME"
python3 -m zipfile -e dist/a3-workbench-windows-x86_64.zip portable

run_windows() {
  timeout -k 5 60 /wine/bin/wine "$@"
}
installer=dist/a3-workbench-windows-x86_64-setup.exe
run_windows "$installer" /S
user="$WINEPREFIX/drive_c/users/steamuser"
app="$user/AppData/Local/Programs/A3 Workbench"
desktop="$user/Desktop/A3 Workbench.lnk"
menu="$user/AppData/Roaming/Microsoft/Windows/Start Menu/Programs/A3 Workbench.lnk"
test -s "$desktop"
test -s "$menu"
test -s "$app/workbench.ico"
for file in portable/*; do
  cmp "$file" "$app/${file##*/}"
done

echo "Testing installed editor"
run_windows "$app/a3wb.exe" new mission Landing .
cmp Landing.Altis/mission.sqm core/project/starter.sqm
run_windows "$app/a3-workbench.exe" --smoke-test Landing.Altis/mission.sqm
run_windows "$app/a3-workbench.exe" --edit-smoke Landing.Altis/mission.sqm
run_windows "$app/a3-workbench.exe" --texture-smoke
run_windows "$app/a3-workbench.exe" --dialog-smoke test.a3dialog
test -s test.hpp

echo "Testing reinstall and removal"
printf 'keep\n' >"$app/local.txt"
run_windows "$installer" /S
cmp portable/a3wb.exe "$app/a3wb.exe"
run_windows "$app/Uninstall.exe" /S
# The NSIS uninstaller starts a temporary copy before deleting itself.
for _ in {1..100}; do
  if [[ ! -e "$app/Uninstall.exe" ]]; then break; fi
  sleep .1
done
[[ ! -e "$desktop" && ! -e "$menu" ]]
[[ $(find "$app" -mindepth 1 -printf '%P\n') == local.txt ]]
grep -Fx keep "$app/local.txt"
echo "NSIS lifecycle passed"
