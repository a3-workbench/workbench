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
head -c 6 tile.paa >bad.paa
if out/a3-workbench --smoke-test bad.paa; then exit 1; fi
