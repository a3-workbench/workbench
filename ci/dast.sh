#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
[[ $# == 0 ]] || {
  echo "This test takes no arguments." >&2; exit 2
}
[[ -x dist/linux/a3wb ]] || {
  echo "Run make linux first." >&2; exit 1
}
# shellcheck source=ci/tools.sh
source ci/tools.sh
tool nuclei
python3 ci/dast/smoke.py
