#!/usr/bin/env bash
# An offline addon with no game assets or Bohemia tool dependencies.
set -euo pipefail
cli=$(realpath dist/linux/a3wb)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export HOME="$root/home"
project="$root/test addon"
addon="$project/addons/main"
mkdir -p "$HOME" "$project/.hemtt" "$addon"
cat >"$project/.hemtt/project.toml" <<'TOML'
name = "Workbench test"
prefix = "a3wb"
mainprefix = "x"

[version]
major = 0
minor = 1
patch = 0
git_hash = 0
TOML
# shellcheck disable=SC2016 # HEMTT requires a literal dollar-delimited filename.
printf '%s' 'x\a3wb\addons\main' >"$addon/"'$PBOPREFIX$'
printf '%s\n' 'class CfgPatches { class a3wb_main { units[] = {}; weapons[] = {}; requiredVersion = 2.18; requiredAddons[] = {}; }; };' >"$addon/config.cpp"
printf '%s\n' 'private _sum=1+2;' '_sum' >"$addon/fn_total.sqf"
"$cli" format "$project"
grep -F "_sum = " "$addon/fn_total.sqf"
"$cli" check "$project"
"$cli" build "$project"
"$cli" list "$project/.hemttout/build/addons/a3wb_main.pbo" | grep -Fx config.bin
"$cli" list "$project/.hemttout/build/addons/a3wb_main.pbo" | grep -Fx fn_total.sqfc
printf '%s\n' 'class Broken {' >"$addon/config.cpp"
if "$cli" check "$project"; then
  echo 'Invalid configuration passed validation' >&2
  exit 1
fi
