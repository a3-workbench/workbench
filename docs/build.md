# Build A3 Workbench

Run these commands from the repository root on x86-64 Linux with Python 3.11+, curl, Bash, GNU tar
and rootless Podman. The first build downloads the toolchain and needs network
access. Both targets use the same local image, `localhost/a3wb-build`.

```sh
bash scripts/build.sh linux
bash scripts/build.sh windows
```

The image pins the Ubuntu base by digest and checks the Odin and Windows
SDL3 downloads against SHA-256. Ubuntu packages follow the configured archive,
so rebuilding at a later date can pick up package updates. Compilation and
tests run offline in a disposable container with a copy of the source.

## Check the binaries

Both builds test the Linux CLI against temporary mission, addon and HEMTT
folders. Linux also checks the bundled SDL library and renders one frame
using SDL's dummy video driver. The Windows build checks the desktop
executable's SDL import table. It still needs a native Windows run.

```sh
dist/linux/a3wb inspect "/path/to/mission.VR"
dist/linux/a3-workbench "/path/to/mission.VR"
```

The CLI identifies a folder by its first matching marker, in order:
`mission.sqm`, `.hemtt/project.toml`, then `config.cpp`. It exits with 0 for
a match, 1 for an unknown or missing directory, and 2 for incorrect usage.
The desktop startup probe displays the detected type in an SDL window.
Close the window to exit. Neither command edits project files.

For a native Windows check, copy the entire `dist/windows` directory to an
isolated Windows machine and run these commands from that directory.

```powershell
.\a3wb.exe inspect "C:\Projects\mission.VR"
.\a3-workbench.exe "C:\Projects\mission.VR"
```

Keep the SDL library beside the desktop executable. Use the packaged
`--smoke-test` argument to render one frame and close automatically.

## Installers

Run `make package` on x86-64 Linux with rootless Podman. The build produces two portable ZIP archives, a per-user NSIS installer, a Type 2 AppImage and a Flatpak bundle. Check the files with `cd dist && sha256sum -c SHA256SUMS`.

For the AppImage, grant execute permission and run the file. If the host cannot mount it through FUSE, use `--appimage-extract-and-run`. The Flatpak needs the Freedesktop 26.08 runtime. Install it with `flatpak install --user ./a3-workbench-linux-x86_64.flatpak` and start `flatpak run io.github.a3_workbench.Workbench`. Use the folder picker to grant access to project and game directories. Permissions from a single-file picker may cover only that file.

On Windows, install under your own user account or extract the portable ZIP. Keep the executable, SDL library and HEMTT together. Local builds are unsigned.
