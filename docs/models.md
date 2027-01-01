# Convert a static mesh to editable P3D

Install Blender 5.0 or later on `PATH`, or set `A3WB_BLENDER` to the absolute
path of the Blender executable. Use `blender.exe` on Windows. The converter
uses Blender's OBJ and FBX importers. No Blender add-on is required.

```sh
a3wb model crate.obj crate.p3d
a3wb model crate.fbx painted.p3d --texture my_addon/data/crate_co.paa --material my_addon/data/crate.rvmat
```

Choose a new output file. Workbench starts Blender in the background with
factory settings and automatic script execution disabled. Process trusted
inputs only. Blender can resolve external files referenced by a model.

## Export behavior

- All static mesh objects share one editable MLOD 1.0 visual LOD. The exporter
  applies world transforms, triangulates faces and writes split normals.
- The model uses Blender's imported scale, with one Blender unit treated as
  one meter. Check the origin, scale and facing in Object Builder.
- The active UV layer supplies per-corner coordinates. Texture and material
  overrides require a UV layer on each mesh. Without overrides and UVs,
  coordinates default to zero.
- Overrides apply to every face. Use relative virtual paths including the
  addon prefix. The converter writes backslash separators. It neither copies
  the referenced PAA and RVMAT files nor converts Blender materials.
- Armatures, unapplied modifiers and shape keys are unsupported. The exporter
  limits output to one million vertices and one million triangles. It does
  not create collision geometry, named selections, animations or other LODs.

## Verification

Run `bash scripts/test-model.sh dist/linux/a3wb` with Blender and Python 3.
The test imports two original triangle fixtures, checks the binary layout,
coordinates, UVs and material references, and verifies failure handling.
Tested with Blender 5.0.1 on Linux. Native Windows, Object Builder and game
compatibility still require verification.

Format references include the [P3D MLOD format](https://community.bistudio.com/wiki/P3D_File_Format_-_MLOD)
and [Arma 3 Object Builder's format definitions](https://github.com/MrClock8163/Arma3ObjectBuilder/blob/master/Arma3ObjectBuilder/io/data_p3d.py).
