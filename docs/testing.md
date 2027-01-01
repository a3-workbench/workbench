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

## Optional Altis integration

Run `bash scripts/test-altis.sh "/path/to/Arma 3/Addons"` after building the Linux container. The test mounts local assets read-only and renders a scene in Kavala without launching the game. It checks visible geometry, texture sampling, picking, cache reuse and reduced detail settings. Never include the source game archives or personal mission files in fixtures.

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

Copy the new `A3WBFlightTest.Altis` directory into the game's `Missions` directory and `@WBProbe` into the game root. Stop if either name already exists. Open that installed mission in Workbench, choose **Scenario / Quick play with mod** and select the installed `@WBProbe`. Review the Steam prompt. Wait for the simulation to run for several seconds, close the session, then select its new report.

```sh
python3 scripts/mission_probe.py check "/path/to/Arma3_x64_session.rpt"
```

The checker requires the expected mission, a local NATO rifleman near the airfield spawn, the addon patch, and a live player after three seconds. It rejects incomplete checks and detected SQF expression errors. Remove only the test directories you copied. Never commit a report or player profile.

On Linux with Steam Flatpak and Proton, the generated mission and HEMTT addon passed these checks via Steam launch arguments. The editor report reader also found both records in the completed log. Native Windows, Eden round trips and dedicated server tests remain separate checks.

### Parallel software rendering

Three alternating serial and parallel runs of the Kavala orbit fixture on a Ryzen 9 5900X gave median wall times of 74.15 and 66.41 ms per frame. CPU time rose from about 76 to 82 ms and resident memory from 429 to 441 MiB. All 19 sampled color and picking buffers matched. Small surfaces below 160,000 pixels stay serial.
