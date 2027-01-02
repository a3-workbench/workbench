#!/usr/bin/env bash
set -euo pipefail
source ci/tools.sh
tool shfmt
tool ruff
ruff check --select I --fix quality ci core/model scripts
shfmt -w ci scripts
ruff format quality ci core/model scripts
tool odinfmt
# odinfmt can exit successfully after reporting a parse failure in a directory.
log=$(mktemp)
trap 'rm -f "$log"' EXIT
for tree in apps core; do
  odinfmt "$tree" -w 2>&1 | tee "$log"
  if grep -Fq 'Failed to format' "$log"; then exit 1; fi
done
