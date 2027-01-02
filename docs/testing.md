# Testing

Run commands from the repository root. The build scripts use Bash and Podman
on Linux. The repository checks use Python 3.11 or later, curl, tar and unzip. GNU Make provides shortcuts.

| Command | Check |
| --- | --- |
| `make check` | Check Odin file and procedure lengths with `python3 -m quality.check`. |
| `make test` | Test the checks with `python3 -m unittest discover -s quality`. |
| `make lint` | Run `bash ci/lint.sh`. |
| `make linux` | Run Odin tests and build with `bash scripts/build.sh linux`. |
| `make windows` | Run Odin tests and cross-compile with `bash scripts/build.sh windows`. |

`make verify` runs these checks in order and stops on failure. To format a
change, run `make format` and review the diff before repeating the checks.

The build runs Odin vet checks with warnings treated as errors, then finds
Odin test packages under `core/`. It checks for memory leaks and exercises
the CLI against generated inputs. The Linux target also tests SDL rendering
with a dummy display, a valid PAA and a truncated texture.

`make format` runs odinfmt, shfmt and Ruff. The first invocation downloads
tools into `.tools/`. Each row in `ci/tools.lock` records a name, the archive
SHA-256, the executable SHA-256 and the GitHub download path. Check both
hashes against a trusted release when updating a tool.

## Pull requests

Add a failing case for a bug, confirm it reproduces the problem, then run the
same case with the fix. Prefer small fixtures that fail for one reason.
For a file reader, include valid input, truncated data and an unsupported
version. For a writer, reopen the result and check that unrelated data survives.

CI uses advanced CodeQL analysis for GitHub Actions and Python. CodeQL does
not cover Odin. Review changes to binary parsing, memory ownership and
process execution directly and exercise their error paths in Odin tests.

Run `make dast` after `make linux`. Nuclei checks three fixed CLI responses
through an isolated loopback fixture. This covers command behavior only.
There is no public HTTP service in the current build.

## Native release checks

`make verify` runs the Linux editors in isolated Xvfb and headless Weston sessions. The test compares generated HPP files and exercises keyboard input on compositors without the Wayland text input protocol.

Test the built packages on Linux with X11 and Wayland and on an isolated
Windows runner or VM. Cross-compilation alone cannot verify installation,
graphics drivers or Steam integration. Record the commit, package, platform,
steps and results. If a required test cannot run, leave the release check open.

## Asset tests

`make verify` runs texture round trips with HEMTT, then tests OBJ and FBX conversion in a separate Blender container. The scene and textures are synthetic. CI checks P3D headers, normals, UVs, virtual paths and failure cases. The desktop smoke tests use SDL software rendering without launching Arma 3.

## Installed worlds

Build the Linux image and run the following from the checkout. The Workshop directory is optional. Specify world IDs as a space-separated list. Each path is mounted read-only inside a network-isolated container.

```sh
A3WB_TEST_WORLD_NAMES="Altis Stratis Malden Tanoa Enoch VR ChernarusRedux" \
  bash scripts/test-worlds.sh "/path/to/Arma 3" "/path/to/workshop/content/107410"
```

The suite checks discovery, MCP queries, world switches, terrain rendering and centre-ray picking. It logs map size, sample count, imagery mode, world object count and visible objects. A camera over open water can draw no objects. Use Eden for visual comparison and to check spawn positions.

## Optional Altis integration

Run `bash scripts/test-altis.sh "/path/to/Arma 3/Addons"` after building the Linux container. The test mounts local assets read-only and renders Kavala and the Stratis map without launching the game. It checks the Stratis tile borders, island bounds, land and sea elevations, minimap centre and texture lifetime. It checks visible geometry, texture sampling, picking, cache reuse and reduced detail settings. Never include the source game archives or personal mission files in fixtures.

### Frame profiling

Set `A3WB_PROFILE=1` for the Altis test to print elapsed and CPU milliseconds per frame, resident memory and the mesh and texture cache footprint. The first frame includes scene drawing and texture decoding after terrain and archive indexing. The stationary sample contains 30 presentations. The moving sample orbits in 12 increments of 0.01 radians. The test uses the SDL software renderer at 800 by 480 with allocator tracking.

On a Ryzen 9 5900X, one comparison at Kavala gave the following results. These are observations for this fixture, not release thresholds.

| Measurement | Baseline at 0c598b9 | Updated renderer |
| --- | ---: | ---: |
| First frame | 303.35 ms | 250.43 ms |
| Stationary frame | 11.09 ms | 0.30 ms |
| Orbit frame | 99.09 ms | 72.69 ms |
| Orbit CPU time per frame | 101.78 ms | 74.77 ms |
| Resident memory after orbit | 502.4 MiB | 428.7 MiB |
| Mesh and texture cache after orbit | 89.6 MiB | 52.9 MiB |

Both runs drew 5,265 objects. The new renderer processed 312,524 triangles, up from 302,233. Changes include a cached terrain layer, shared texture pixels, compact world transforms, vertex projection reuse, subpixel culling and reuse of static shadows. Check similar object counts before comparing other runs.

## Steam single-player check

Use an empty staging path. The preparation command creates a mission and mod and invokes HEMTT on the generated source.

```sh
python3 scripts/mission_probe.py prepare dist/linux/a3wb /tmp/a3wb-flight
```

Preparation also generates `probe.sqf` from a client graph. The Linux build exercises preparation offline. Only run a fixture you prepared yourself. Close Arma first. Set `GAME` to the installation containing `arma3_x64.exe` and `REPORTS` to Arma's local report directory. Under Proton the reports are usually in `steamapps/compatdata/107410/pfx/drive_c/users/steamuser/AppData/Local/Arma 3`.

```sh
python3 scripts/mission_probe.py run /tmp/a3wb-flight "$GAME" "$REPORTS" --launch
```

Add `--flatpak` for Steam Flatpak, or supply the Steam executable with `--steam`. Review any Steam prompt. The runner installs uniquely named copies, launches Arma through Steam and reads only new reports. It requires a local NATO rifleman near the Altis airfield, the addon patch, exactly two client graph ticks and a live player after three seconds. A launch error, failed assertion or timeout returns a nonzero status. The default timeout is 180 seconds. Set `--timeout` to change it.

Close the test window when finished. The runner leaves Steam and the game process under your control. It removes unchanged files it created, including on timeout. If it reports locked or changed paths, inspect them after closing Arma. Never commit reports or player profiles.

To recheck a completed run, use the mission name printed at launch, without the terrain suffix.

```sh
python3 scripts/mission_probe.py check "/path/to/Arma3_x64_session.rpt" --mission "$MISSION"
```

For a manual check of **Scenario / Quick play with mod**, copy the staged `A3WBFlightTest.Altis` into `Missions` and `@WBProbe` into the game root. Stop if either name exists. Open that installed mission, select the installed mod and check the report without `--mission`. Remove only your test copies. Use `check --legacy` only for old fixtures without a graph.

The automated Steam Flatpak run on Linux with Proton reported two graph ticks, an active addon, a live local player at 3.009 seconds and normal shutdown after closing the window. Both temporary paths were removed. Native Windows, Eden and multiplayer need separate checks.

### Parallel software rendering

Three alternating serial and parallel runs of the Kavala orbit fixture on a Ryzen 9 5900X gave median wall times of 74.15 and 66.41 ms per frame. CPU time rose from about 76 to 82 ms and resident memory from 429 to 441 MiB. All 19 sampled color and picking buffers matched. Small surfaces below 160,000 pixels stay serial.

### Windows installer

After `make package`, run the following on Linux with the absolute path to a trusted Proton installation. The test mounts only its `files` directory read-only and runs the installer in an offline container with a disposable prefix and virtual display.

```sh
bash scripts/verify-nsis.sh "/path/to/Proton - Experimental/files"
```

The test compares the installed files with the portable ZIP, checks the Desktop and Start Menu shortcuts, creates and edits a mission, exercises the texture and dialog tools, reinstalls the same version and uninstalls. A local file must survive removal. The native Windows CI job also checks the uninstall registry entry. Verify upgrades from the previous released version separately.

### Linux packages

After `make package`, run `bash scripts/verify-linux-packages.sh` on a Linux host with FUSE 3, Flatpak and the system Freedesktop 26.08 runtime. The test mounts the AppImage, installs the Flatpak in a temporary user directory and compares both copies of `LEGAL.md` with the repository. It exercises the editor with a synthetic mission and texture. The Flatpak must be able to read the selected mission without writing to it or reading a sibling directory. This test uses explicit filesystem permissions. Check the desktop portal and file picker separately.

### Native graphics tests

Build the test executable in the same Linux Podman image as the editor. Keep the matching SDL shared library beside it. Run the binary from a disposable directory on a machine with display access. The synthetic check reads back a triangle to verify depth, transparent pixels, orientation and texture sampling across MSAA and shadow settings.

```sh
odin test apps/desktop -keep-executable -out:graphics -o:speed -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_NAMES=main.tests_gpu_scene
A3WB_TEST_GPU=gpu SDL_GPU_DRIVER=vulkan ./graphics
A3WB_TEST_GPU=opengl ./graphics
```

For a real scene, use the same build command with `-define:ODIN_TEST_NAMES=main.gpu_profile`. Point `A3WB_GPU_ALTIS` at the installed Addons directory. Keep captures local.

```sh
export A3WB_GPU_ALTIS="/path/to/Arma 3/Addons"
A3WB_PROFILE=1 SDL_RENDER_DRIVER=gpu SDL_GPU_DRIVER=vulkan ./graphics
A3WB_PROFILE=1 SDL_RENDER_DRIVER=opengl ./graphics
```

Set `A3WB_DOCK_TEST=1` when running desktop tests with an SDL display. Check that a row in the detached Entities window selects the same object and closing one panel leaves the other open. For the installed carrier test, mount both the base Addons and Jets/Addons folders under one game directory and set `A3WB_TEST_ALTIS` to the base Addons path.

The hidden 1280 by 720 window renders 120 orbit frames and two 60-frame pans at different distances. Report p95 and maximum frame times alongside cold loading. The frame timer covers CPU work and submission through SDL presentation. It excludes display scanout. The model loader can spread new LODs over several frames during movement. Set `A3WB_GPU_CAPTURE=1` only in an empty scratch directory to write `viewport.png`, `street.png` and the Kavala cutaway in `interior.png`. Compare `sunset.png` and `night.png` at the same camera and inspect the local placement opening in `lens.png`. The additional captures `actors.png` and `skyline.png` show the airfield and distant structures. Verify mesh picking at 19 and 110 m for a soldier, Hunter and container. The skyline test sets the orbit distance to 3.1 km with a 6 km visibility limit. Check the exposed floor, stairwell and wall materials. The profile also tests picking through the cutaway.

To exercise installed unit packs, mount the game and a unit mod read-only. Set `A3WB_TEST_ALTIS` to the game Addons folder and `A3WB_TEST_UNITS` to the mod folder. Run `odin test core/library` for each pack. The test checks infantry discovery and reads a referenced model.

OpenGL reads the GLSL sources embedded at build time. After editing either shader, run `bash scripts/shaders.sh` with `glslc` installed to regenerate the matching Vulkan SPIR-V files. Include both versions in the same change.

### Visible frame pacing

Build the desktop tests as above with `-define:ODIN_TEST_NAMES=main.visible_profile`. Run on a native desktop and keep the editor window visible. Close the window to interrupt the run. The test opens a disposable starter mission and reads installed Altis data. It does not launch Arma 3.

```sh
export A3WB_VISIBLE_ALTIS="/path/to/Arma 3/Addons"
SDL_RENDER_DRIVER=gpu SDL_GPU_DRIVER=vulkan ./graphics
SDL_RENDER_DRIVER=opengl ./graphics
```

The test requests a 1920 by 1080 window and prints the actual window and scene dimensions. It presents the full editor at a target of 60 Hz for three 180-frame passes over Kavala. The camera orbits, zooms from 165 m to 14 m, then pans 144 m at street level. The first draw is timed separately after archive indexing. Each sample includes event polling, scene and UI drawing, and SDL presentation. The frame budget excludes the pacing wait. A late frame exceeds 16.67 ms. Pending counts show how often workers were still loading assets. Compare final object counts and resident memory along with p95, p99 and the slowest frame.
