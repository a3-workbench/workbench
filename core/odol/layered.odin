// SPDX-License-Identifier: MPL-2.0
package odol

import "core:strings"

// Multi-stage rock materials carry their diffuse layers in an embedded
// RVMAT instead of the direct ODOL texture table. Resolve only a single
// unambiguous material binding. Keep proxies and unbound geometry untouched.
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
	name, ok := material_string(&input)
	if !ok ||
	   !strings.has_suffix(name, ".rvmat") ||
	   len(input) < 121 ||
	   word(input, 0) != 11 {return "", {}}
	// Six colours, power, shader IDs and light/fog modes precede the surface.
	input = input[120:]
	if _, valid := material_string(&input); !valid || len(input) < 16 {return "", {}}
	n, transforms := word(input, 8), word(input, 12)
	if n != 15 || transforms < 1 || transforms > 32 {return "", {}}
	input = input[16:]
	path: string
	index := 0
	for stage in 0 ..< n {
		if len(input) < 4 {return "", {}}
		input = input[4:]
		texture, valid := material_string(&input)
		if !valid || len(input) < 5 {return "", {}}
		if stage < 4 && path == "" && strings.has_suffix(texture, "_co.paa") {
			path = texture
			index = word(input, 0)
		}
		input = input[5:]
	}
	if path == "" || index >= transforms || len(input) < 52 * transforms {return "", {}}
	uv_data := input[index * 52:]
	if word(uv_data, 0) != 1 {return "", {}}
	transform: [6]f32
	for offset, i in ([6]int{4, 8, 16, 20, 40, 44}) {
		value := scalar(uv_data, offset)
		if !(abs(value) <= 128) {return "", {}}
		transform[i] = value
	}
	if abs(transform[0] * transform[3] - transform[1] * transform[2]) < 0.00001 {return "", {}}
	return texture_name(path), transform
}
