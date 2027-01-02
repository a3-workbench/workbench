// SPDX-License-Identifier: MPL-2.0
package odol

import "core:strings"

// Multi-stage rock materials carry their diffuse layers in an embedded
// RVMAT instead of the direct ODOL texture table. Handle the single-material case
// here. Mixed sections need mask sampling during texture binding.
@(private)
bind_layer :: proc(mat: ^Materials, data, records: []u8) {
	if len(mat.paths) != 0 ||
	   len(records) < 34 ||
	   word(records, 0) != 1 ||
	   word(records, 30) != 0 ||
	   half(records, 24) != 0xffff ||
	   word(records, 26) & 0x10000000 != 0 {return}
	path, transform := diffuse_layer(data)
	if path == "" {return}
	delete(mat.paths)
	mat.paths = make([]string, 1)
	mat.paths[0] = path
	for &face in mat.faces {face = 0}
	for &uv in mat.uv {
		u, v := uv.x, uv.y
		uv.x = u * transform[0] + v * transform[2] + transform[4]
		uv.y = u * transform[1] + v * transform[3] + transform[5]
	}
}

@(private)
material_string :: proc(input: ^[]u8) -> (string, bool) {
	b := input^
	size := strings.index_byte(string(b[:min(len(b), 1024)]), 0)
	if size < 0 {return "", false}
	input^ = b[size + 1:]
	return string(b[:size]), true
}

// ODOL 73 material version 11. Read the first named colour layer of
// the four base layers and the UV transform referenced by that stage.
// Later stages encode masks, detail, ambient shadows and normals.
@(private)
diffuse_layer :: proc(data: []u8) -> (string, [6]f32) {
	if len(data) < 8 || word(data, 0) != 0 || word(data, 4) != 1 {return "", {}}
	input := data[8:]
	record, ok := read_material(&input, true)
	if !ok {return "", {}}
	for i in 0 ..< 4 {
		if strings.has_suffix(record.paths[i], "_co.paa") {
			return texture_name(record.paths[i]), record.transforms[i]
		}
	}
	return "", {}
}
