#!/usr/bin/env bash
# Synthetic geometry only. Blender 5 and Python 3 must be available.
set -euo pipefail
cli=$(realpath "${1:-out/a3wb}")
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
cd "$root"
export HOME="$root"
cat >"plain mesh.obj" <<'OBJ'
v 0 0 0
v 1 0 0
v 0 1 0
f 1 2 3
OBJ
cat >tile.obj <<'OBJ'
v 0 0 0
v 1 0 0
v 0 1 0
vt 0.25 0.125
vt 1 0
vt 0 1
f 1/1 2/2 3/3
OBJ
cat >tile.fbx <<'FBX'
; FBX 7.4.0 project file
FBXHeaderExtension:  {
    FBXHeaderVersion: 1003
    FBXVersion: 7400
}
GlobalSettings:  {
    Version: 1000
    Properties70:  {
        P: "UpAxis", "int", "Integer", "",1
        P: "UpAxisSign", "int", "Integer", "",1
        P: "FrontAxis", "int", "Integer", "",2
        P: "FrontAxisSign", "int", "Integer", "",1
        P: "CoordAxis", "int", "Integer", "",0
        P: "CoordAxisSign", "int", "Integer", "",1
        P: "UnitScaleFactor", "double", "Number", "",100
    }
}
Objects:  {
    Geometry: 1, "Geometry::Tile", "Mesh" {
        Vertices: *9 { a: 0,0,0,1,0,0,0,1,0 }
        PolygonVertexIndex: *3 { a: 0,1,-3 }
        LayerElementUV: 0 {
            Version: 101
            Name: "UVMap"
            MappingInformationType: "ByPolygonVertex"
            ReferenceInformationType: "Direct"
            UV: *6 { a: 0.25,0.125,1,0,0,1 }
        }
        Layer: 0 {
            Version: 100
            LayerElement:  {
                Type: "LayerElementUV"
                TypedIndex: 0
            }
        }
    }
    Model: 2, "Model::Tile", "Mesh" {
        Version: 232
    }
}
Connections:  {
    C: "OO",1,2
    C: "OO",2,0
}
FBX
for kind in obj fbx; do
  "$cli" model "tile.$kind" "$kind.p3d" --texture "sample/paint_co.paa" --material "sample/paint.rvmat"
done
"$cli" model "plain mesh.obj" "plain mesh.p3d"
python3 - <<'PY'
import math
import struct
from pathlib import Path

for name in ["obj", "fbx", "plain mesh"]:
    with Path(name + ".p3d").open("rb") as f:
        def unpack(fmt):
            return struct.unpack("<" + fmt, f.read(struct.calcsize("<" + fmt)))
        assert unpack("4sII4s6I") == (b"MLOD", 257, 1, b"P3DM", 28, 256, 3, 3, 1, 0)
        points = [unpack("3fI") for _ in range(3)]
        normals = [unpack("3f") for _ in range(3)]
        assert all(math.isclose(math.dist(n, (0, 0, 0)), 1, abs_tol=1e-5) for n in normals)
        assert unpack("I") == (3,)
        corners = [unpack("IIff") for _ in range(3)]
        assert sorted(c[0] for c in corners) == [0, 1, 2]
        assert sorted(c[1] for c in corners) == [0, 1, 2]
        assert f.read(20) == bytes(20)
        if name != "plain mesh":
            refs = b"sample\\paint_co.paa\0sample\\paint.rvmat\0"
            assert f.read(len(refs)) == refs
            uv = {tuple(round(x, 5) for x in points[i][:3]): (u, v) for i, _, u, v in corners}
            assert uv == {(0,0,0): (.25,.875), (1,0,0): (1,1), (0,1,0): (0,0)}, uv
        else:
            assert f.read(2) == bytes(2)
        assert f.read() == b"TAGG\x01#EndOfFile#\0" + struct.pack("<If", 0, 1.0)
PY
cp obj.p3d saved
if "$cli" model tile.obj obj.p3d; then exit 1; fi
cmp saved obj.p3d
if "$cli" model tile.obj bad.p3d --texture ../outside.paa; then exit 1; fi
if "$cli" model "plain mesh.obj" bad.p3d --texture sample/test.paa; then exit 1; fi
[[ ! -e bad.p3d ]]
