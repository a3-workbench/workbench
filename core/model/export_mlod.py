# SPDX-License-Identifier: MPL-2.0
"""Blender background worker. Write one static Arma visual LOD."""

import argparse
import json
import math
import struct
import sys
from pathlib import Path

import bpy


def import_meshes(source):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if source.suffix.lower() == ".obj":
        result = bpy.ops.wm.obj_import(filepath=str(source))
    else:
        result = bpy.ops.wm.fbx_import(filepath=str(source), use_anim=False)
    if "FINISHED" not in result:
        raise ValueError("Blender could not import the model")
    meshes = []
    for obj in bpy.context.scene.objects:
        if obj.type == "ARMATURE":
            raise ValueError("Export a static mesh without its armature")
        if obj.type != "MESH":
            continue
        mesh = obj.data
        if mesh.shape_keys or obj.modifiers:
            raise ValueError("Apply modifiers and bake shape keys before export")
        if mesh.polygons:
            meshes.append(obj)
    if not meshes:
        raise ValueError("No mesh faces found")
    return meshes


def checked(*values):
    if not all(map(math.isfinite, values)):
        raise ValueError("Non-finite position, normal or UV")
    return values


def encode_refs(texture, material):
    return (texture + "\0" + material + "\0").replace("/", "\\").encode("ascii")


def material_refs(meshes, args):
    """Resolve only slots used by faces. An unused mapping is usually a typo."""
    overrides = {}
    if args.slots:
        for slot in json.loads(args.slots.read_text(encoding="utf-8")):
            overrides[slot["name"]] = encode_refs(
                slot["texture"] or args.texture, slot["material"] or args.material
            )
    default = encode_refs(args.texture, args.material)
    used = set()
    result = []
    for obj in meshes:
        refs = {}
        for index in {tri.material_index for tri in obj.data.loop_triangles}:
            slots = obj.material_slots
            name = slots[index].name if index < len(slots) else ""
            used.add(name)
            refs[index] = overrides.get(name, default)
            if refs[index] != bytes(2) and not obj.data.uv_layers.active:
                raise ValueError(
                    f"{obj.name}: material assignment requires UV coordinates"
                )
        result.append(refs)
    if missing := overrides.keys() - used:
        available = sorted(used - {""})[:20]
        raise ValueError(
            f"Unused mappings: {sorted(missing)!r}. Used materials: {available!r}"
        )
    return result


def write_meshes(file, meshes, references):
    vertices = sum(len(obj.data.vertices) for obj in meshes)
    triangles = sum(len(obj.data.loop_triangles) for obj in meshes)
    if vertices > 1_000_000 or triangles > 1_000_000:
        raise ValueError("Exceeded one million vertices or triangles")

    # One split normal per triangle corner. MLOD stores XYZ as east, up, north.
    file.write(
        struct.pack(
            "<4sII4s6I",
            b"MLOD",
            257,
            1,
            b"P3DM",
            28,
            256,
            vertices,
            triangles * 3,
            triangles,
            0,
        )
    )
    for obj in meshes:
        for vertex in obj.data.vertices:
            x, y, z = obj.matrix_world @ vertex.co
            file.write(struct.pack("<3fI", *checked(x, z, y), 0))

    for obj in meshes:
        mesh = obj.data
        normals = mesh.corner_normals
        transform = obj.matrix_world.to_3x3().inverted().transposed()
        for tri in mesh.loop_triangles:
            if tri.area == 0:
                raise ValueError("Degenerate triangle")
            for loop in tri.loops:
                n = transform @ normals[loop].vector
                n.normalize()
                if not n.length:
                    raise ValueError("Zero-length normal")
                file.write(struct.pack("<3f", *checked(-n.x, -n.z, -n.y)))

    base = normal = 0
    for obj, refs in zip(meshes, references, strict=True):
        mesh = obj.data
        uv = mesh.uv_layers.active
        order = (2, 1, 0) if obj.matrix_world.to_3x3().determinant() < 0 else (0, 1, 2)
        for tri in mesh.loop_triangles:
            file.write(struct.pack("<I", 3))
            for i in order:
                loop = tri.loops[i]
                point = base + mesh.loops[loop].vertex_index
                u, v = uv.data[loop].uv if uv else (0, 1)
                file.write(struct.pack("<IIff", point, normal + i, *checked(u, 1 - v)))
            file.write(bytes(20))  # Unused fourth corner and face flags
            file.write(refs[tri.material_index])
            normal += 3
        base += len(mesh.vertices)
    file.write(b"TAGG\x01#EndOfFile#\0" + struct.pack("<If", 0, 1.0))


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--texture", default="")
    parser.add_argument("--material", default="")
    parser.add_argument("--slots", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    meshes = import_meshes(args.source.absolute())
    refs = material_refs(meshes, args)
    output = args.output.open("xb")
    try:
        with output:
            write_meshes(output, meshes, refs)
    except BaseException:
        args.output.unlink(missing_ok=True)
        raise


main()
