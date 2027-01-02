// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mesh"
import "../../core/odol"
import "../../core/paa"
import "../../core/terrain"
import "core:strings"

// Runway and taxiway decals are authored as coplanar triangles. Project
// their original texture coordinates onto the ground tiles, so terrain
// tessellation cannot cut through the runway or hide painted markings.
Airfield :: struct {
	surfaces: [2][dynamic]Paving_Face,
	paint:    [3]paa.Image,
	models:   []bool,
	aprons:   [dynamic][2]f64,
}
Paving_Face :: struct {
	points: [3][2]f64,
	uv:     [3][2]f32,
}

free_airfield :: proc(a: ^Airfield) {
	for tex in a.paint {delete(tex.pixels)}
	for faces in a.surfaces {delete(faces)}
	delete(a.models)
	delete(a.aprons)
	a^ = {}
}

read_paving :: proc(
	a: ^Airfield,
	idx: ^library.Index,
	path: string,
) -> (
	result: [2][dynamic]Paving_Face,
) {
	data, ok := library.read_model(idx, path)
	if !ok {return}
	defer delete(data)
	mat: odol.Materials
	defer odol.destroy_materials(&mat)
	model, valid := odol.scenery(data, 2, &mat, true)
	defer mesh.destroy(&model)
	if !valid ||
	   len(model.faces) > 512 ||
	   len(model.faces) != len(mat.faces) ||
	   len(mat.uv) != len(model.vertices) {return}
	for face, i in model.faces {
		slot := mat.faces[i]
		if slot < 0 || slot >= len(mat.paths) {continue}
		name := mat.paths[slot]
		layer := 0
		if strings.has_suffix(
			name,
			"decals_runway_ca.paa",
		) {layer = 1} else if !strings.has_suffix(name, "asphalt_runway_ca.paa") {continue}
		if a.paint[layer].width == 0 {a.paint[layer], _ = library.read_texture(idx, name, 512)}
		if a.paint[layer].width == 0 {continue}
		tri: Paving_Face
		for v, j in face {
			p := model.vertices[v]
			tri.points[j] = {f64(p.x), f64(p.z)}
			tri.uv[j] = mat.uv[v]
		}
		append(&result[layer], tri)
	}
	return
}

index_airfield :: proc(d: ^Terrain_Data) {
	a := &d.roads.airfield
	w := &d.world
	a.models = make([]bool, len(w.models))
	local: map[int][2][dynamic]Paving_Face
	defer delete(local)
	apron := -1
	for path, i in w.models {
		if !strings.contains(path, `\roads_f\runway\`) ||
		   strings.contains(path, "runwaylights") {continue}
		if strings.has_suffix(path, "invisibleroadway_square_f.p3d") {apron = i; continue}
		if len(local) >= 128 || strings.contains(path, "invisible") {continue}
		parts := read_paving(a, &d.archive, path)
		if len(parts[0]) + len(parts[1]) == 0 {continue}
		local[i] = parts
		a.models[i] = true
	}
	defer {for _, parts in local {for faces in parts {delete(faces)}}}
	if apron >=
	   0 {a.paint[2], _ = library.read_texture(&d.archive, `a3\map_data\gdt_concrete_co.paa`, 256)}
	for &o in w.objects {
		id := int(o.model)
		if id == apron &&
		   len(a.aprons) < 30000 {append(&a.aprons, [2]f64{f64(o.position.x), f64(o.position.z)})}
		if !a.models[id] {continue}
		if len(a.surfaces[0]) + len(a.surfaces[1]) >= 120000 {free_airfield(a); return}
		pose := terrain.pose(&o)
		if !sensible_basis(pose) {continue}
		for faces, k in local[id] {
			for face in faces {
				placed := face
				for uv, i in face.points {
					p := pose[3] + pose[0] * f32(uv.x) + pose[2] * f32(uv.y)
					placed.points[i] = {f64(p.x), f64(p.z)}
				}
				append(&a.surfaces[k], placed)
			}
		}
	}
}
