// SPDX-License-Identifier: MPL-2.0
package mesh

import le "core:encoding/endian"
import "core:strings"

// Read the first P3DM visual LOD. Mesh positions retain their model-space scale.
// Texture, material and tag strings are opaque data, never filesystem paths.
parse_mlod :: proc(data: []u8) -> (m: Mesh, ok: bool) {
	m, ok = read_mlod(data)
	if !ok {destroy(&m)}
	return
}

read_mlod :: proc(data: []u8) -> (m: Mesh, ok: bool) {
	if len(data) < 40 ||
	   len(data) > 32 << 20 ||
	   string(data[:4]) != "MLOD" ||
	   mlod_word(data, 4) != 257 ||
	   mlod_word(data, 8) < 1 ||
	   mlod_word(data, 8) > 128 ||
	   string(data[12:16]) != "P3DM" ||
	   mlod_word(data, 16) != 28 ||
	   mlod_word(data, 20) != 256 {return}
	vertices, normals, faces := mlod_word(data, 24), mlod_word(data, 28), mlod_word(data, 32)
	cursor := 40 + 16 * vertices + 12 * normals
	if vertices < 3 ||
	   vertices > 500000 ||
	   faces < 1 ||
	   faces > 500000 ||
	   cursor + 74 * faces > len(data) {return}
	m.vertices = make([dynamic]Point, vertices)
	m.faces = make([dynamic][3]int, 0, faces)
	for &p, i in m.vertices {
		for &value, k in p {
			value = transmute(f32)le.unchecked_get_u32le(data[40 + 16 * i + 4 * k:])
			if !(abs(value) <= 1e10) {return}
		}
	}
	for _ in 0 ..< faces {
		if cursor + 74 > len(data) {return}
		count := mlod_word(data, cursor)
		if count != 3 && count != 4 {return}
		corners: [4]int
		for j in 0 ..< count {
			at := cursor + 4 + j * 16
			corners[j] = mlod_word(data, at)
			if corners[j] >= vertices || mlod_word(data, at + 4) >= normals {return}
		}
		append(&m.faces, [3]int{corners[0], corners[1], corners[2]})
		if count == 4 {append(&m.faces, [3]int{corners[0], corners[2], corners[3]})}
		if len(m.faces) > 500000 {return}
		cursor += 72
		for _ in 0 ..< 2 {
			_, valid := mlod_string(data, &cursor)
			if !valid {return}
		}
	}
	ok = visual_tags(data, cursor)
	return
}

mlod_word :: proc(data: []u8, offset: int) -> int {
	return int(le.unchecked_get_u32le(data[offset:]))
}

mlod_string :: proc(data: []u8, cursor: ^int) -> (string, bool) {
	start := cursor^
	if start >= len(data) {return "", false}
	end := strings.index_byte(string(data[start:min(len(data), start + 4096)]), 0)
	if end < 0 {return "", false}
	cursor^ += end + 1
	return string(data[start:start + end]), true
}

visual_tags :: proc(data: []u8, start: int) -> bool {
	if start + 4 > len(data) || string(data[start:start + 4]) != "TAGG" {return false}
	cursor := start + 4
	for _ in 0 ..< 65536 {
		cursor += 1
		tag, ok := mlod_string(data, &cursor)
		if !ok || cursor + 4 > len(data) {return false}
		size := mlod_word(data, cursor)
		cursor += 4 + size
		if cursor + 4 > len(data) {return false}
		if tag == "#EndOfFile#" {
			resolution := transmute(f32)le.unchecked_get_u32le(data[cursor:])
			return size == 0 && resolution >= 0 && resolution < 10000
		}
	}
	return false
}
