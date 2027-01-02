# A3 Workbench

[![Supported Platforms: Windows and Linux](docs/badges/platforms.svg)](docs/build.md)
[![Continuous integration](docs/badges/ci.svg)](https://github.com/a3-workbench/workbench/actions/workflows/ci.yml)
[![CodeQL](docs/badges/codeql.svg)](https://github.com/a3-workbench/workbench/actions/workflows/codeql.yml)
[![License MPL 2.0](docs/badges/license.svg)](LICENSE)
[![Join A3 Workbench on Fluxer](docs/badges/fluxer.svg)](https://fluxer.gg/ZcIYVck5)

A desktop editor and command-line toolkit for Arma 3 missions and addons on Linux and Windows.

[Build and install](docs/build.md) · [Mission editor](docs/mission.md) · [Releases](https://github.com/a3-workbench/workbench/releases) · [Roadmap](TODO.md)

![A squad and its markers in the Workbench terrain view of Kavala](docs/screenshots/harbour.webp)

**In development.** Workbench edits Eden missions and previews [installed and modded worlds](docs/mission.md#installed-worlds). Run the mission in Arma 3 to check gameplay. The [release checklist](TODO.md) tracks multiplayer testing, runtime debugging and support for additional worlds.

## Start a mission

1. Open `mission.sqm` with **Ctrl+O**, or press **Ctrl+Shift+N** to create a mission and choose its world.
2. Select a unit and press **Enter** to edit its attributes. Use **Shift+P** for the group's route. Press **Ctrl+K** to find other commands.
3. Press **Ctrl+S** in the mission editor to save a numbered copy. Review it in Eden before replacing your original.

The optional terrain preview and class browser read your local Arma 3 installation. Check the [content permissions](LEGAL.md#arma-3-and-official-tools) before loading game assets.

| Map and terrain | Visual SQF editor | Graphics settings | Indoor placement | Entity density | USS Freedom |
| --- | --- | --- | --- | --- | --- |
| [![Split map and 3D views](docs/screenshots/survey.webp)](docs/screenshots/survey.webp) | [![Branching graph and generated SQF](docs/screenshots/sequence.webp)](docs/screenshots/sequence.webp) | [![Terrain and object settings](docs/screenshots/graphics.webp)](docs/screenshots/graphics.webp) | [![See through a roof while placing a rifleman](docs/screenshots/cutaway.webp)](docs/screenshots/cutaway.webp) | [![Placement heatmap in Kavala](docs/screenshots/density.webp)](docs/screenshots/density.webp) | [![Aircraft carrier in the 3D viewport](docs/screenshots/carrier.webp)](docs/screenshots/carrier.webp) |

## Tools

| Task | Documentation |
| --- | --- |
| Edit entities, triggers, waypoints, weather and SQF graphs | [Mission editor](docs/mission.md) |
| Search classes, browse files and capture the viewport | [Desktop tools](docs/desktop-tools.md) |
| Convert textures and import static OBJ or FBX meshes | [PAA editor](docs/textures.md) · [P3D conversion](docs/models.md) |
| Design dialogs, convert audio and prepare Workshop manifests | [Dialogs](docs/dialogs.md) · [Asset tools](docs/tools.md) |
| Inspect archives and build addons | [PBO](docs/pbo.md) · [HEMTT](docs/hemtt.md) |
| Connect an MCP client to a project or a local wiki | [Workspace API](docs/mcp.md) · [Offline wiki](docs/workbench-wiki.md) |

## Command line

With `a3wb` on your path, run these commands in a writable directory. The first creates a new mission folder. The others inspect it.

```sh
a3wb new mission Landing .
a3wb new mission Patrol . --world Tanoa
a3wb inspect Landing.Altis/mission.sqm
a3wb entities Landing.Altis/mission.sqm
```

Use `a3wb --help` for the command list. Run `a3wb graph sequence.a3graph` to print SQF from a saved graph.

## Development

Build with rootless Podman on x86-64 Linux. The [build guide](docs/build.md) lists prerequisites and package formats.

```sh
make linux
make verify
make package
```

[Contributing](CONTRIBUTING.md) · [Testing](docs/testing.md) · [Release verification](docs/releases.md) · [Security](SECURITY.md) · [Branding](branding/README.md)

## AI disclosure

We use GPT 6.3 Astra and other AI models during development. AI-assisted changes still need review and testing. The editor and CLI work without an AI service. MCP integration is optional.

## License and contact

Original code is licensed under [MPL 2.0](LICENSE). A3 Workbench is an independent community project. Bohemia Interactive a.s. has not authorized or endorsed it. Arma and related marks belong to Bohemia Interactive a.s. The screenshots depict separately licensed game content.

[Legal notices](LEGAL.md) · [a3workbench@fastmail.com](mailto:a3workbench@fastmail.com)
