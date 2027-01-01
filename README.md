# A3 Workbench

A mission editor and modding toolkit for Arma 3 on Linux and Windows.

![Kavala in the Workbench terrain editor](docs/screenshots/harbour.webp)

Open an Eden mission, edit entities and group routes, then save a numbered copy.
Select your Arma 3 folder on first start to load Altis, models and textures.
The preview renders static scenery. Gameplay runs in Arma 3.

[Mission editing](docs/mission.md) · [Build and install](docs/build.md) · [Releases](https://github.com/a3-workbench/workbench/releases)

| Split view | Visual SQF graph | Graphics |
| --- | --- | --- |
| [![Map and terrain](docs/screenshots/survey.webp)](docs/screenshots/survey.webp) | [![SQF graph](docs/screenshots/sequence.webp)](docs/screenshots/sequence.webp) | [![Graphics preferences](docs/screenshots/graphics.webp)](docs/screenshots/graphics.webp) |

## Tools

- Create missions, mods and terrain projects with Ctrl+Shift+N or `a3wb new`.
- Browse classes, paint faces and sequence animations in [Desktop tools](docs/desktop-tools.md).
- Format SQF, lint, build and release addons with [HEMTT](docs/hemtt.md).
- Inspect [PBOs](docs/pbo.md) and [binary missions](docs/rap.md).
- Edit [textures](docs/textures.md), [audio](docs/tools.md#audio) and [dialogs](docs/dialogs.md).
- Preview [3D models](docs/models.md) and convert OBJ or FBX to editable P3D with Blender.
- Stage a [Workshop manifest](docs/tools.md#workshop) or query a [local wiki](docs/workbench-wiki.md).
- Inspect or create local projects through [MCP](docs/mcp.md).

## Development

Run `make linux` or `make windows` with rootless Podman. Use `make verify` for checks and `make package` for installers and portable archives.

[Roadmap](TODO.md) · [Contributing](CONTRIBUTING.md) · [Branding](branding/README.md) · [Testing](docs/testing.md) · [Security](SECURITY.md) · [MPL 2.0](LICENSE)

A3 Workbench is an independent community project. Bohemia Interactive does not sponsor or endorse it. Screenshots show locally installed Arma 3 content. Game files and wiki archives are excluded from distributions.
