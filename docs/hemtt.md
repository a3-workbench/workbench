# Check and build an addon

Run these commands with a trusted HEMTT project directory. The directory
must contain `.hemtt/project.toml`.

```sh
a3wb format "My addon"
a3wb check "My addon"
a3wb build "My addon"
```

Format rewrites source files in place. In the project window select Format and then Apply. Lint runs HEMTT check. Build compiles supported SQF sources into SQFC inside the addon PBO. HEMTT settings and source compatibility determine which scripts compile.

Workbench starts [HEMTT](https://hemtt.dev/commands/) in the selected
directory. It passes one argument, `format`, `check` or `build`, and connects its
input and output to your terminal. HEMTT inherits the environment and may
run project hooks. Opening or inspecting a folder never triggers a build.

The packages include HEMTT 1.25.0, its GPLv2 license and a matching source
archive. To use a development build without the bundled tool, install `hemtt` (`hemtt.exe` on Windows) beside `a3wb` or in an absolute
directory on `PATH`. The adjacent copy takes precedence. The CLI ignores
empty and relative search entries. It does not download tools.

The CLI returns HEMTT's exit status after a normal run. Workbench reports
an invalid project with status 2, a process failure with 126, and a missing
HEMTT installation with 127.
