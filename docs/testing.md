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

Test the built packages on Linux with X11 and Wayland and on an isolated
Windows runner or VM. Cross-compilation alone cannot verify installation,
graphics drivers or Steam integration. Record the commit, package, platform,
steps and results. If a required test cannot run, leave the release check open.

## Asset tests

`make verify` runs texture round trips with HEMTT, then tests OBJ and FBX conversion in a separate Blender container. The scene and textures are synthetic. CI checks P3D headers, normals, UVs, virtual paths and failure cases. The desktop smoke tests use SDL software rendering without launching Arma 3.

## Optional Altis integration

Run `bash scripts/test-altis.sh "/path/to/Arma 3/Addons"` after building the Linux container. The test mounts local assets read-only and renders a scene in Kavala without launching the game. It checks visible geometry, texture sampling, picking, cache reuse and reduced detail settings. Never include the source game archives or personal mission files in fixtures.
