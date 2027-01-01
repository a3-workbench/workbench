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
