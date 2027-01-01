#!/usr/bin/env bash
set -euo pipefail
source ci/tools.sh
for name in actionlint shellcheck shfmt ruff zizmor; do tool "$name"; done
shfmt -d ci scripts
shellcheck -x ci/*.sh scripts/*.sh
ruff check quality ci
ruff format --check quality ci
actionlint
zizmor --offline --min-severity medium .github/workflows
