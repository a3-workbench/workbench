# A3 Workbench

A desktop editor and command-line toolkit for Arma 3 modding on Linux and Windows.

Create an Eden mission, place objects and triggers, then save a separate
copy. With a local Arma 3 installation, view Altis in 3D alongside the map.

## Development build

Run `make linux` or `make windows` on Linux with rootless Podman. Outputs
go to `dist/linux` or `dist/windows`. See [Build instructions](docs/build.md).

- Connect an agent to a [local wiki archive](docs/workbench-wiki.md) with `a3wb wiki`.
- [Edit missions](docs/mission.md) using the desktop app or CLI.
- Identify a mission, addon or HEMTT project with `a3wb inspect <directory>`.
- Validate text mission syntax and [inspect binary missions](docs/rap.md) with `a3wb inspect mission.sqm`.
- [Check and build an addon](docs/hemtt.md) with bundled HEMTT.
- [List a PBO](docs/pbo.md) without extracting its contents.
- [Convert and edit PNG or PAA textures](docs/textures.md) in the desktop app or CLI.
- [Trim WAV audio and convert to Ogg Vorbis](docs/tools.md#audio).
- [Prepare a private Workshop manifest](docs/tools.md#workshop).
- Preview OBJ meshes and [convert OBJ and FBX meshes](docs/models.md) to editable P3D with Blender.
- [Design an Arma dialog](docs/dialogs.md) with `a3-workbench --dialog panel.a3dialog`.
- [Move a waypoint](docs/mission.md) in a separate copy of a text mission.

The terrain view currently supports Altis. The terrain view does not load game models or simulate gameplay.

[Issues](https://github.com/a3-workbench/workbench/issues) · [Testing](docs/testing.md) · [Releases](docs/releases.md)

[Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MPL 2.0](LICENSE)

A3 Workbench is an independent community project. Bohemia Interactive does not sponsor or endorse it. Game files and wiki archives are not included.
