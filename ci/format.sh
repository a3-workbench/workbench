#!/usr/bin/env bash
set -euo pipefail
source ci/tools.sh
tool shfmt
tool ruff
ruff check --select I --fix quality ci
shfmt -w ci scripts
ruff format quality ci
