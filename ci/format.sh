#!/usr/bin/env bash
set -euo pipefail
source ci/tools.sh
tool shfmt
tool ruff
ruff check --select I --fix quality ci core/model
shfmt -w ci scripts
ruff format quality ci core/model
tool odinfmt
odinfmt apps -w
odinfmt core -w
