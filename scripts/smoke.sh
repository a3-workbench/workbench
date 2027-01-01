#!/usr/bin/env bash
# Integration cases for a mission copy and a 4x4 DXT1 texture.
set -euo pipefail
cat >mission.sqm <<'SQM'
version=54;
class Mission {
  class Entities {
    class Item0 {dataType="Waypoint"; id=42; position[]={0,0,0};};
  };
};
SQM
[[ $(out/a3wb inspect mission.sqm) == "Text mission" ]]
out/a3wb move-waypoint mission.sqm 42 16 1 3 copy.sqm
sed 's/{0,0,0}/{16,1,3}/' mission.sqm >expected.sqm
cmp expected.sqm copy.sqm
if out/a3wb move-waypoint mission.sqm 42 99 0 0 copy.sqm; then exit 1; fi
cmp expected.sqm copy.sqm
if out/a3wb move-waypoint mission.sqm 999 0 0 0 missing.sqm; then exit 1; fi
[[ ! -e missing.sqm ]]
printf '\001\377\0\0\004\0\004\0\010\0\0\0\370\037\0\344\0\0\0' >tile.paa
export SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software
out/a3-workbench --smoke-test tile.paa
out/a3-workbench --smoke-test mission.sqm
out/a3-workbench --smoke-test .
head -c 6 tile.paa >bad.paa
if out/a3-workbench --smoke-test bad.paa; then exit 1; fi

# Run the stdio adapter without any wiki data or network access.
(
  fixture=$(mktemp -d)
  trap 'rm -rf "$fixture"' EXIT
  mkdir "$fixture/tool kit" "$fixture/bin"
  cp out/a3wb "$fixture/bin/"
  cd "$fixture"
  export ARMA_WIKI_ZIM="$PWD/guide #1.zim" ARMA_WIKI_INDEX="$PWD/cache file.gz"
  cat >"tool kit/arma-wiki-mcp" <<'SERVER'
#!/bin/sh
set -eu
[ "$ARMA_WIKI_ZIM" = "$PWD/guide #1.zim" ]
[ "$ARMA_WIKI_INDEX" = "$PWD/cache file.gz" ]
if [ "$#" -ne 0 ]; then
  [ "$#" = 1 ] && [ "$1" = -check ] || exit 9
  echo checked
  exit 0
fi
IFS= read -r input
[ "$input" = '{"jsonrpc":"2.0","id":1,"method":"ping"}' ]
echo diagnostic >&2
echo '{"jsonrpc":"2.0","id":1,"result":{}}'
SERVER
  chmod +x "tool kit/arma-wiki-mcp"
  PATH=.:"$fixture/tool kit" bin/a3wb wiki --check >result
  grep -Fxq checked result
  status=0
  PATH=":.:tool kit" bin/a3wb wiki --check 2>err || status=$?
  [[ $status == 127 ]]
  PATH=. bin/a3wb wiki --help >help.txt
  grep -q ARMA_WIKI_ZIM help.txt
  cp "tool kit/arma-wiki-mcp" bin/
  printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"ping"}' | PATH=. bin/a3wb wiki >reply 2>err
  [[ $(cat reply) == '{"jsonrpc":"2.0","id":1,"result":{}}' ]]
  grep -Fxq diagnostic err
  status=0
  bin/a3wb wiki -rebuild-index 2>err || status=$?
  [[ $status == 2 ]]
)
