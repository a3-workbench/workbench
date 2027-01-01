# A3 Workbench

A desktop editor and command-line toolkit for Arma 3 modding on Linux and Windows.

The first release will focus on building addons, browsing game assets and editing
missions on installed terrains. The goal is to place a patrol in 3D, edit its
route on the map, then run the mission in Arma 3 and inspect the results.

## Status

The first build includes a workspace inspector and an SDL3 startup check.
The mission editor is in development.

Run `make linux` to build and test the Odin code in Podman. Use
`a3wb inspect <directory>` to identify an addon, mission or HEMTT project.

[Open issues](https://github.com/a3-workbench/workbench/issues) · [Testing](docs/testing.md)

[Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MPL 2.0](LICENSE)
