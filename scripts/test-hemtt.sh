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
# Reopen a client graph. Only validated source may reach the addon.
graph="$root/demo.a3graph"
printf 'A3GRAPH\t1\tClient\tfn_demo.sqf\t0\t0\t0\t0\t1\nIf_Day\t0\t0\t\n' >"$graph"
if "$cli" graph "$graph" >"$root/invalid" 2>"$root/issue"; then
  exit 1
fi
test ! -s "$root/invalid"
grep -F 'node 1' "$root/issue"
printf 'A3GRAPH\t1\tClient\tfn_demo.sqf\t0\t0\t0\t0\t8\n' >"$graph"
for node in If_Day Repeat:3 Wait:0.5 Hint:Hi End Else Log:Night End; do
  IFS=: read -r kind value <<<"$node"
  printf '%s\t0\t0\t%s\n' "$kind" "$value" >>"$graph"
done
"$cli" graph "$graph" >"$addon/fn_demo.sqf"
grep -Fx 'if (!hasInterface) exitWith {};' "$addon/fn_demo.sqf"
grep -F 'sleep 0.5;' "$addon/fn_demo.sqf"
"$cli" format "$project"
grep -F "_sum = " "$addon/fn_total.sqf"
"$cli" check "$project"
"$cli" build "$project"
"$cli" list "$project/.hemttout/build/addons/a3wb_main.pbo" | grep -Fx config.bin
"$cli" list "$project/.hemttout/build/addons/a3wb_main.pbo" | grep -Fx fn_total.sqfc
"$cli" list "$project/.hemttout/build/addons/a3wb_main.pbo" | grep -Fx fn_demo.sqfc
printf '%s\n' 'class Broken {' >"$addon/config.cpp"
if "$cli" check "$project"; then
  echo 'Invalid configuration passed validation' >&2
  exit 1
fi
