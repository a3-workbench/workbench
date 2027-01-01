#!/usr/bin/env bash
# Run inside the packaging container. Input is the checked portable archive.
set -euo pipefail
unzip -q "dist/a3-workbench-$1-x86_64.zip" -d payload
rsvg-convert payload/workbench.svg -o icon.png
if [[ $1 == windows ]]; then
  convert icon.png -define icon:auto-resize=256,128,64,48,32,16 workbench.ico
  # shellcheck disable=SC2016 # INSTDIR is an NSIS variable.
  for file in payload/*; do printf 'Delete "$INSTDIR\\%s"\n' "${file##*/}"; done >remove-files.nsh
  makensis -V2 -NOCD packaging/installer.nsi
  test -s a3-workbench-windows-x86_64-setup.exe
  exit
fi
id=io.github.a3_workbench.Workbench
root=app/files
mkdir -p "$root/bin" "$root/share/applications" "$root/share/icons/hicolor/256x256/apps"
mv payload/* "$root/bin/"
cp packaging/workbench.desktop "$root/share/applications/$id.desktop"
cp icon.png "$root/share/icons/hicolor/256x256/apps/$id.png"
mkdir app/var
cat >app/metadata <<META
[Application]
name=$id
runtime=org.freedesktop.Platform/x86_64/26.08
sdk=org.freedesktop.Sdk/x86_64/26.08
META
flatpak build-finish --command=a3-workbench --socket=wayland --socket=fallback-x11 --share=ipc --device=dri --socket=pulseaudio --talk-name=org.kde.StatusNotifierWatcher app
# The trusted icon is validated inside the offline Podman container.
flatpak build-export --disable-sandbox repo app
flatpak build-bundle --runtime-repo=https://flathub.org/repo/flathub.flatpakrepo repo a3-workbench-linux-x86_64.flatpak "$id"
mv "$root" AppDir
cp packaging/workbench.desktop "AppDir/$id.desktop"
cp icon.png "AppDir/$id.png"
cp icon.png AppDir/.DirIcon
cat >AppDir/AppRun <<'LAUNCH'
#!/bin/sh
exec "$(dirname "$0")/bin/a3-workbench" "$@"
LAUNCH
chmod +x AppDir/AppRun
image=a3-workbench-linux-x86_64.AppImage
mksquashfs AppDir content.squashfs -noappend -all-root -no-progress -processors 2 -comp zstd
cat /opt/runtime content.squashfs >"$image"
chmod +x "$image"
"./$image" --appimage-extract >/dev/null
cmp squashfs-root/bin/a3-workbench AppDir/bin/a3-workbench
