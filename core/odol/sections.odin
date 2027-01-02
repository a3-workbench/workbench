// SPDX-License-Identifier: MPL-2.0
package odol

import "core:strings"

Layer_Face :: -3

Layer_Set :: struct {
	mask_transform: [6]f32,
	mask:           string,
	slots:          [4]int,
	transform:      [4][6]f32,
	primary:        int,
}

destroy_layers :: proc(m: ^Materials) {
	for layer in m.layers {delete(layer.mask)}
	delete(m.layers)
	delete(m.secondary)
	m.layers = nil
	m.secondary = nil
}

@(private)
Layer_Record :: struct {
	paths:      [5]string,
	transforms: [5][6]f32,
}

// ODOL 73 embeds version 11 RVMAT records. Walk the complete stage and
// transform lists, including the trailing TI stage between records.
@(private)
read_material :: proc(input: ^[]u8, last: bool) -> (Layer_Record, bool) {
	name, ok := material_string(input)
	if !ok ||
	   !strings.has_suffix(name, ".rvmat") ||
	   len(input^) < 121 ||
	   word(input^, 0) != 11 {return {}, false}
	input^ = input^[120:]
	if _, valid := material_string(input); !valid || len(input^) < 16 {return {}, false}
	stages, count := word(input^, 8), word(input^, 12)
	if stages > 32 || count > 32 {return {}, false}
	input^ = input^[16:]
	layer: Layer_Record
	indices: [5]int
	for i in 0 ..< stages {
		if len(input^) < 4 {return {}, false}
		input^ = input^[4:]
		path, valid := material_string(input)
		if !valid || len(input^) < 5 {return {}, false}
		if stages == 15 && i < 5 {
			layer.paths[i] = path
			indices[i] = word(input^, 0)
		}
		input^ = input^[5:]
	}
	if len(input^) < 52 * count {return {}, false}
	for idx, i in indices {
		if layer.paths[i] == "" {continue}
		if idx >= count {layer.paths[i] = ""; continue}
		data := input^[idx * 52:]
		if word(data, 0) != (5 if i == 4 else 1) {layer.paths[i] = ""; continue}
		for offset, k in ([6]int{4, 8, 16, 20, 40, 44}) {
			v := scalar(data, offset)
			if !(abs(v) <= 128) {return {}, false}
			layer.transforms[i][k] = v
		}
		t := layer.transforms[i]
		if abs(t[0] * t[3] - t[1] * t[2]) < 0.00001 {layer.paths[i] = ""}
	}
	input^ = input^[52 * count:]
	if !last {
		if len(input^) < 4 {return {}, false}
		input^ = input^[4:]
		if _, valid := material_string(input); !valid || len(input^) < 5 {return {}, false}
		input^ = input^[5:]
	}
	return layer, true
}

@(private)
add_layer :: proc(mat: ^Materials, record: Layer_Record) -> int {
	layer := Layer_Set {
		slots   = {-1, -1, -1, -1},
		primary = -1,
	}
	for i in 0 ..< 4 {
		if len(mat.paths) >= 32 {break}
		path := record.paths[i]
		if len(path) < 7 || !strings.equal_fold(path[len(path) - 7:], "_co.paa") {continue}
		name := texture_name(path)
		if name == "" {continue}
		slot := len(mat.paths)
		paths := make([]string, slot + 1)
		copy(paths, mat.paths)
		paths[slot] = name
		delete(mat.paths)
		mat.paths = paths
		if layer.primary < 0 {layer.primary = slot}
		layer.slots[i] = slot
		layer.transform[i] = record.transforms[i]
	}
	if layer.primary < 0 {return -1}
	layer.mask = texture_name(record.paths[4])
	layer.mask_transform = record.transforms[4]
	append(&mat.layers, layer)
	return layer.primary
}

@(private)
bind_sections :: proc(mat: ^Materials, data: []u8) {
	needed: [256]bool
	any_layer := false
	for face in mat.faces {
		if face <= Layer_Face {needed[Layer_Face - face] = true; any_layer = true}
	}
	if !any_layer {destroy_layers(mat); return}
	slots: [256]int
	for &slot in slots {slot = -1}
	input := data[4:]
	for _ in mat.paths {
		if _, ok := material_string(&input); !ok {input = nil; break}
	}
	if len(input) >= 4 {
		count := word(input, 0)
		input = input[4:]
		if count <= len(needed) {
			for i in 0 ..< count {
				record, valid := read_material(&input, i == count - 1)
				if !valid {break}
				if needed[i] {slots[i] = add_layer(mat, record)}
			}
		}
	}
	for &face in mat.faces {if face <= Layer_Face {face = slots[Layer_Face - face]}}
	if len(mat.layers) == 0 {destroy_layers(mat)}
}
