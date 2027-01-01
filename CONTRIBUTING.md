# Contributing to A3 Workbench

Start with an [existing issue](https://github.com/a3-workbench/workbench/issues)
or open one describing the workflow you want to improve. For security issues,
follow the [private reporting process](SECURITY.md).

Read the [legal notices](LEGAL.md) before submitting assets, screenshots or file format changes. Cite the public specification or other authorized source for format changes and use synthetic fixtures. Include credits and license terms for any third-party material you are permitted to share.

## Development

Create a branch from `master`. Keep each change focused enough to review and test
on its own. Use Podman for the development toolchain and automated tests.
Run desktop integration checks on Linux or an isolated Windows machine.

From the repository root, run `make` to list the available commands. Start
with `make linux` for an Odin build and tests. Run `make verify` before
opening a pull request. See [Testing](docs/testing.md) for individual checks
and the native release tests.

Use tabs for Odin indentation. Keep Odin files within 400 lines of code
and named procedures within 80. The check excludes blank lines and comments.

Use small, original test fixtures. Keep game files, Workshop content, personal
profiles and signing keys out of the repository. If a test needs installed
content, document the required addon, version and steps to reproduce it.

## Pull requests

Use Conventional Commits such as `feat(cli): inspect a mission` or
`fix(paa): reject truncated blocks`. Use the same form for PR titles.


Open a pull request against `master` and link the issue. Explain the change from
the modder's perspective. Include the commands you ran, the results and any
checks you could not run.

- For a bug fix, include a regression test or a reproducible case.
- For interface changes, include a screenshot and the display scale.
- For mission file changes, verify that Eden reopens the result and that
  unrelated entities, attributes and links survive.

Contributions to the Workbench source are licensed under the
[Mozilla Public License 2.0](LICENSE).

## Agent-assisted changes

Follow [AGENTS.md](AGENTS.md) and the [contribution checklist](.agents/skills/contributing/SKILL.md). Review generated changes and record the tests you ran.
