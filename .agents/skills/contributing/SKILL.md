---
name: contributing
description: Prepare a focused Workbench change, add a regression test, run Podman gates and assemble a reviewable pull request.
---

Read [CONTRIBUTING.md](../../../CONTRIBUTING.md) and the [source map](../../references/source-map.md). Inspect git status and preserve unrelated work. Reproduce the problem and add a failing check at the smallest useful boundary. Keep fixtures local and synthetic.

Run `make check test`, `make format`, `git diff --check` and `make verify`. Inspect formatter changes before staging. Use `make package` for installer changes. Verify installers separately from cross-compilation. Keep actions pinned to reviewed commits with least privileges.

Review `git diff --cached` for generated files and private data. Use a Conventional Commit, link the issue and describe what changed for a modder. List actual test platforms, failures, omissions and any migration needed. Use the private security process for vulnerabilities.
