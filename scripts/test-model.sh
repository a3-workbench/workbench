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

# Two UV-mapped triangles, each with its own source material.
cat >panel.mtl <<'MTL'
newmtl Red Paint
Kd 1 0 0
newmtl Metal
Kd 0 0 1
MTL
cat >panel.obj <<'OBJ'
mtllib panel.mtl
v 0 0 0
v 1 0 0
v 0 1 0
v 1 1 0
vt 0 0
vt 1 0
vt 0 1
vt 1 1
usemtl Red Paint
f 1/1 2/2 3/3
usemtl Metal
f 2/2 4/4 3/3
OBJ

# Mirror along X in the object transform. Preserve local winding and UVs.
cat >panel.fbx <<'FBX'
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
    Geometry: 1, "Geometry::Panel", "Mesh" {
        Vertices: *12 { a: 0,0,0,1,0,0,0,1,0,1,1,0 }
        PolygonVertexIndex: *6 { a: 0,1,-3,1,3,-3 }
        LayerElementUV: 0 {
            Version: 101
            Name: "UVMap"
            MappingInformationType: "ByPolygonVertex"
            ReferenceInformationType: "Direct"
            UV: *12 { a: 0,0,1,0,0,1,1,0,1,1,0,1 }
        }
        LayerElementMaterial: 0 {
            Version: 101
            Name: ""
            MappingInformationType: "ByPolygon"
            ReferenceInformationType: "IndexToDirect"
            Materials: *2 { a: 0,1 }
        }
        Layer: 0 {
            Version: 100
            LayerElement:  {
                Type: "LayerElementUV"
                TypedIndex: 0
            }
            LayerElement:  {
                Type: "LayerElementMaterial"
                TypedIndex: 0
            }
        }
    }
    Model: 2, "Model::Panel", "Mesh" {
        Version: 232
        Properties70:  {
            P: "Lcl Scaling", "Lcl Scaling", "", "A",-1,1,1
        }
    }
    Material: 3, "Material::Red Paint", "" {
        Version: 102
        ShadingModel: "phong"
    }
    Material: 4, "Material::Metal", "" {
        Version: 102
        ShadingModel: "phong"
    }
}
Connections:  {
    C: "OO",1,2
    C: "OO",2,0
    C: "OO",3,2
    C: "OO",4,2
}
FBX
for kind in obj fbx; do
  "$cli" model "panel.$kind" "panel-$kind.p3d" \
    --texture sample/base.paa --material sample/base.rvmat \
    --slot-texture 'Red Paint=sample/red.paa' \
    --slot-material 'Red Paint=sample/red.rvmat' \
    --slot-material 'Metal=sample/metal.rvmat'
done

python3 - <<'PY'
import struct
from pathlib import Path

for kind, sign in [("obj", 1), ("fbx", -1)]:
    with Path(f"panel-{kind}.p3d").open("rb") as f:
        def unpack(fmt):
            return struct.unpack("<" + fmt, f.read(struct.calcsize("<" + fmt)))

        assert unpack("4sII4s6I") == (b"MLOD", 257, 1, b"P3DM", 28, 256, 4, 6, 2, 0)
        points = [tuple(round(v, 5) for v in unpack("3fI")[:3]) for _ in range(4)]
        normals = [tuple(round(v, 5) for v in unpack("3f")) for _ in range(6)]
        assert set(points) == {(0,0,0), (sign,0,0), (0,1,0), (sign,1,0)}, points
        seen = set()
        for _ in range(2):
            assert unpack("I") == (3,)
            corners = [unpack("IIff") for _ in range(3)]
            assert f.read(20) == bytes(20)
            xyz = [points[i] for i, _, _, _ in corners]
            a, b, c = xyz
            cross_z = (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0])
            assert cross_z == 1, xyz
            for i, n, u, v in corners:
                assert normals[n] == (0,0,cross_z), normals
                assert (u,v) == (sign*points[i][0], 1-points[i][1])
            red = (0, 0, 0) in xyz
            seen.add(red)
            refs = (b"sample\\red.paa\0sample\\red.rvmat\0" if red
                    else b"sample\\base.paa\0sample\\metal.rvmat\0")
            assert f.read(len(refs)) == refs
        assert seen == {True, False}
        assert f.read() == b"TAGG\x01#EndOfFile#\0" + struct.pack("<If", 0, 1.0)
PY
if "$cli" model panel.obj bad.p3d --slot-texture Missing=test.paa; then exit 1; fi
if "$cli" model panel.obj bad.p3d --slot-material Metal=../outside.rvmat; then exit 1; fi
if "$cli" model panel.obj bad.p3d --slot-texture Metal=x.paa --slot-texture Metal=y.paa; then exit 1; fi
[[ ! -e bad.p3d ]]
