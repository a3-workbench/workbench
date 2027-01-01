#!/usr/bin/env bash
set -euo pipefail
source ci/tools.sh
for name in actionlint shellcheck shfmt ruff zizmor; do tool "$name"; done
shfmt -d ci scripts
shellcheck -x ci/*.sh scripts/*.sh
ruff check quality ci core/model scripts
ruff format --check quality ci core/model scripts
actionlint
zizmor --offline --min-severity medium .github/workflows
tool odinfmt
while IFS= read -r -d '' file; do
  odinfmt "$file" | diff -u "$file" -
done < <(find apps core -type f -name '*.odin' -print0)
