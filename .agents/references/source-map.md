# Source map

| Task | Start here | Check |
| --- | --- | --- |
| SQM text and binary | `core/mission`, `core/rap`, `core/scene` | [Mission workflow](../../docs/mission.md) |
| Asset decoding | `core/pbo`, `core/paa`, `core/odol`, `core/library` | [Models](../../docs/models.md), [textures](../../docs/textures.md) |
| Terrain and picking | `core/terrain`, `core/raster`, `apps/desktop/scenery.odin` | `scripts/test-altis.sh`, `scripts/test-worlds.sh` |
| GPU scene | `apps/desktop/gpu.odin`, `apps/desktop/shaders/` | [Native graphics tests](../../docs/testing.md#native-graphics-tests), `scripts/shaders.sh` |
| SQF generation | `core/sqf`, `apps/desktop/script.odin` | Generated text and audience tests |
| Projects and builds | `core/project`, `core/toolchain` | [HEMTT](../../docs/hemtt.md) |
| Distribution | `ci/package.py`, `scripts/make-installers.sh`, `packaging/` | [Releases](../../docs/releases.md) |

Consult the [local wiki integration](../../docs/workbench-wiki.md) for engine behavior. Check the command page for version, locality and multiplayer effects. Keep source archives outside Git.
