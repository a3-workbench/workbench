# A3 Workbench

Use the nearest package tests and the repository workflows in [CONTRIBUTING.md](CONTRIBUTING.md). Keep pull requests against `master` and use Conventional Commits. Run `make check test` early, `make format` before review and `make verify` for integration. Report the exact checks skipped.

## Ownership

- Put format and domain logic in `core/`. Keep parsing independent of the SDL event loop. Both front ends should call the same implementation.
- Keep CLI argument handling in `apps/cli/`. Desktop commands, events and drawing live in `apps/desktop/`. Add commands to the search palette and keep shortcuts discoverable.
- Retain the 400-code-line file and 80-code-line procedure limits. Split by responsibility. Fix failing gates at the source.
- Use rootless Podman for builds. Keep writable test files inside the container. Mount installed addons read-only. Use synthetic missions or disposable copies.
- Never launch a game, run a project hook, publish a mod or sign a release as a side effect of a test. Exercise argument builders in isolation. Ask before live runtime tests.
- Treat archive paths, scripts and project configuration as untrusted data. Never commit game files, personal profiles, wiki dumps, tokens, generated executables or signing material.
- Keep exports exclusive. Avoid writes in redraw, hover and polling code. Retain original mission bytes for conflict checks. Release SDL resources on the render thread.

## Local skills

| Change | Guide |
| --- | --- |
| User-facing text | [Editing](.agents/skills/no-ai-slop/SKILL.md) |
| Interface or artwork | [Design review](.agents/skills/no-ai-design-slop/SKILL.md) |
| Patch and PR preparation | [Contributing](.agents/skills/contributing/SKILL.md) |
| Scene or performance | [Profiling](.agents/skills/renderer-profiling/SKILL.md) |
| Mission import and export | [Formats](.agents/skills/mission-formats/SKILL.md) |

Use the [source map](.agents/references/source-map.md) to locate implementation and tests. Keep these links current when moving files.
