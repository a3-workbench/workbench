# A3 Workbench

A desktop editor and command-line toolkit for Arma 3 modding on Linux and Windows.

The first release will focus on building addons, browsing game assets and editing
missions on installed terrains. The goal is to place a patrol in 3D, edit its
route on the map, then run the mission in Arma 3 and inspect the results.

## Development build

Run `make linux` or `make windows` on Linux with rootless Podman. Outputs
go to `dist/linux` or `dist/windows`. See [Build instructions](docs/build.md).

- Connect an agent to a [local wiki archive](docs/workbench-wiki.md) with `a3wb wiki`.
- [View mission positions](docs/mission.md) on a 2D grid with a minimap.
- Identify a mission, addon or HEMTT project with `a3wb inspect <directory>`.
- Validate text mission syntax and [inspect binary missions](docs/rap.md) with `a3wb inspect mission.sqm`.
- [Check and build an addon](docs/hemtt.md) with bundled HEMTT.
- [List a PBO](docs/pbo.md) without extracting its contents.
- [Convert and edit PNG or PAA textures](docs/textures.md) in the desktop app or CLI.
- [Convert OBJ and FBX meshes](docs/models.md) to editable P3D with Blender.
- [Design an Arma dialog](docs/dialogs.md) with `a3-workbench --dialog panel.a3dialog`.
- [Move a waypoint](docs/mission.md) in a separate copy of a text mission.

The 3D mission editor is still in development.

[Issues](https://github.com/a3-workbench/workbench/issues) · [Testing](docs/testing.md) · [Releases](docs/releases.md)

[Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MPL 2.0](LICENSE)

A3 Workbench is an independent community project. Bohemia Interactive does not sponsor or endorse it. Game files and wiki archives are not included.
