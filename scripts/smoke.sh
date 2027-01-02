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

# A nested position, a literal backslash and a comment exercise both encoders.
cat >entities.sqm <<'SQM'
class Mission {
  class Entities {
    class Item0 {id=0; dataType="Object"; type="A\B";
      class PositionInfo {position[]={1, /* height */ 2.00, 3};};
    };
    class Item1 {id=4; dataType="Marker"; position[]={5,6,7};};
  };
};
SQM
out/a3wb move-entity entities.sqm 0 -5.25 2 8 "new copy.sqm"
sed 's/{1, \/\* height \*\/ 2.00, 3}/{-5.25, \/* height *\/ 2.00, 8}/' entities.sqm >expected.sqm
cmp expected.sqm "new copy.sqm"
out/a3wb move-entity entities.sqm 0 10 2 3 external.sqm
merge=(out/a3wb merge entities.sqm "new copy.sqm" external.sqm combined.sqm)
if "${merge[@]}"; then exit 1; fi
if "${merge[@]}" --local 0 --disk 0; then exit 1; fi
if "${merge[@]}" --disk 77; then exit 1; fi
test ! -e combined.sqm
"${merge[@]}" --disk 0
if "${merge[@]}" --local 0; then exit 1; fi
cmp combined.sqm external.sqm
out/a3wb entities "new copy.sqm" >entities.jsonl
python3 - <<'PY'
import json
from pathlib import Path

lines = Path("entities.jsonl").read_text().splitlines()
assert [json.loads(line) for line in lines] == [
    dict(id=0, kind="Object", object_type=r"A\B", position=[-5.25, 2, 8]),
    dict(id=4, kind="Marker", object_type="", position=[5, 6, 7]),
]
PY
if out/a3wb move-entity entities.sqm 0 1 2 3 "new copy.sqm"; then exit 1; fi
cmp expected.sqm "new copy.sqm"
for id in 7 -1 0x; do
  if out/a3wb move-entity entities.sqm "$id" 0 0 0 missing.sqm; then exit 1; fi
done
for pos in NaN 1e99 3m; do
  if out/a3wb move-entity entities.sqm 0 "$pos" 0 0 missing.sqm; then exit 1; fi
done
for replacement in 'id=0;' ''; do
  sed "s/id=4;/$replacement/" entities.sqm >invalid.sqm
  if out/a3wb entities invalid.sqm >partial.jsonl; then exit 1; fi
  [[ ! -s partial.jsonl ]]
  if out/a3wb move-entity invalid.sqm 0 1 2 3 missing.sqm; then exit 1; fi
done
[[ ! -e missing.sqm ]]

# Generate a small binary SQM with one positioned waypoint.
python3 - <<'PY'
from pathlib import Path
from struct import pack

def word(n):
    return pack("<I", n)

end = word(147)
data = (
    b"\0raP" + word(0) + word(8) + end
    + b"\0\2\1\2version\0" + word(54) + b"\0Mission\0" + word(49) + end
    + b"\0\1\0Entities\0" + word(69) + end
    + b"\0\1\0Item0\0" + word(86) + end
    + b"\0\3\1\0dataType\0Waypoint\0\1\2id\0" + word(7)
    + b"\2position\0\3" + b"".join(b"\2" + word(n) for n in (1, 2, 3))
    + end + word(0)
)
Path("binary.sqm").write_bytes(data)
PY
out/a3wb move-entity binary.sqm 7 1 2 3 unchanged.sqm
cmp binary.sqm unchanged.sqm
out/a3wb move-entity binary.sqm 7 3.5 -5 17 edited.sqm
out/a3wb entities edited.sqm >binary.jsonl
python3 - <<'PY'
import json
from pathlib import Path

assert Path("edited.sqm").read_bytes().startswith(b"\0raP")
assert json.loads(Path("binary.jsonl").read_text()) == dict(
    id=7, kind="Waypoint", object_type="", position=[3.5, -5, 17]
)
PY

printf '\001\377\0\0\004\0\004\0\010\0\0\0\370\037\0\344\0\0\0' >tile.paa
export SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software
out/a3-workbench --smoke-test tile.paa
out/a3-workbench --smoke-test mission.sqm
out/a3-workbench --edit-smoke mission.sqm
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

export SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software
printf 'v 0 0 0\nv 1 0 0\nv 1 1 0\nf 1 2 3\n' >test.obj
out/a3-workbench --smoke-test test.obj
out/a3wb new-mission fresh.sqm
out/a3wb new mission Survey . --world Demo_1
cmp fresh.sqm Survey.Demo_1/mission.sqm
if out/a3wb new mission Survey . --world ../escape; then exit 1; fi
out/a3wb place fresh.sqm Land_Cargo20_blue_F 123.25 4.5 678.75 props.sqm
out/a3wb entities props.sqm | grep -F Land_Cargo20_blue_F
if out/a3wb new-mission props.sqm; then exit 1; fi
if out/a3wb place fresh.sqm 'bad"class' 1 2 3 invalid-prop.sqm; then exit 1; fi
test ! -e invalid-prop.sqm
out/a3-workbench --smoke-test props.sqm
python3 - <<'PY'
import wave
with wave.open("clip.wav", "wb") as stream:
    stream.setparams((2, 2, 44100, 0, "NONE", "none"))
    stream.writeframes(bytes(range(252)) * 700)
PY
out/a3-workbench --smoke-test clip.wav
out/a3wb audio clip.wav cut.wav --start-ms 200 --end-ms 700 --mono --normalize --gain-db -3
test -s cut.wav
out/a3wb place props.sqm EmptyDetectorAreaR50 125 2 900 zones.sqm
out/a3wb entities zones.sqm | grep -F Trigger
out/a3-workbench --smoke-test zones.sqm
