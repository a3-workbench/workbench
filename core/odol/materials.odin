// SPDX-License-Identifier: MPL-2.0
package odol

import "core:strings"

// Owns the default UV channel and virtual diffuse texture names. A section
// with no direct texture starts at index -1 until a layer is resolved.
Materials :: struct {
	uv:        [][2]f32,
	secondary: [][2]f32,
	layers:    [dynamic]Layer_Set,
	paths:     []string,
	faces:     []int,
}

destroy_materials :: proc(mat: ^Materials) {
	destroy_layers(mat)
	for path in mat.paths {delete(path)}
	delete(mat.paths)
	delete(mat.faces)
	delete(mat.uv)
	mat^ = {}
}

half :: proc(data: []u8, offset: int) -> int {
	return int(data[offset]) | int(data[offset + 1]) << 8
}

coordinates :: proc(mat: ^Materials, bounds, packed: []u8, n: int) {
	lo := [2]f32{scalar(bounds, 0), scalar(bounds, 4)}
	hi := [2]f32{scalar(bounds, 8), scalar(bounds, 12)}
	for j in 0 ..< 2 {
		if !(abs(lo[j]) <= 65536 && abs(hi[j]) <= 65536 && lo[j] <= hi[j]) {return}
	}
	mat.uv = make([][2]f32, n)
	for &uv, i in mat.uv {
		for j in 0 ..< 2 {
			s := i16(half(packed, 4 * i + 2 * j))
			t := clamp(f32(s) / 32767, -1, 1) * 0.5 + 0.5
			uv[j] = lo[j] + (hi[j] - lo[j]) * t
		}
	}
}

// Only virtual PBO member names are useful. Never interpret these as host paths.
texture_name :: proc(value: string) -> string {
	s := strings.trim_prefix(value, "\\")
	if len(s) < 5 || !strings.equal_fold(s[len(s) - 4:], ".paa") {return ""}
	if strings.contains(s, "..") ||
	   strings.contains(s, ":") ||
	   strings.has_prefix(s, "\\") ||
	   strings.has_prefix(s, "/") {return ""}
	for ch in s {if ch < 32 || ch > 126 {return ""}}
	out := strings.to_lower(s)
	for &ch in transmute([]u8)out {if ch == '/' {ch = '\\'}}
	return out
}

textures :: proc(mat: ^Materials, data: []u8) -> bool {
	if len(data) < 4 {return false}
	n := word(data, 0)
	if n > 2048 {return false}
	mat.paths = make([]string, n)
	cursor := 4
	for &path in mat.paths {
		if cursor >= len(data) {return false}
		size := strings.index_byte(string(data[cursor:min(cursor + 1024, len(data))]), 0)
		if size < 0 {return false}
		path = texture_name(string(data[cursor:cursor + size]))
		cursor += size + 1
	}
	return true
}

// Section ranges address the unpacked face stream. A triangle occupies
// 16 bytes there, a quad 20. Both halves of a quad share one texture.
sections :: proc(mat: ^Materials, faces, records: []u8, triangles: int) -> bool {
	count := word(records, 0)
	if count == 0 || count > 16384 {return false}
	mat.faces = make([]int, triangles)
	cursor, at, offset, index := 4, 0, 0, 0
	for _ in 0 ..< count {
		if cursor + 30 > len(records) || word(records, cursor) != offset {return false}
		finish := word(records, cursor + 4)
		texture := half(records, cursor + 20)
		if texture >= len(mat.paths) || mat.paths[texture] == "" {texture = -1}
		// ODOL proxy sections store attachment transforms as invisible triangles.
		// Jets can reference an empty texture slot instead of the 0xffff sentinel.
		if texture == -1 && word(records, cursor + 22) & 0x10000000 != 0 {texture = Proxy_Face}
		// Preserve the embedded material number until the material table
		// is decoded. It has a separate index space from direct textures.
		material := word(records, cursor + 26)
		if texture == -1 && material < 256 {texture = Layer_Face - material}
		if material == 0xffffffff {cursor += 1}
		cursor += 30
		if cursor + 4 > len(records) {return false}
		values := word(records, cursor)
		if values > 16 {return false}
		cursor += 8 + 4 * values
		if cursor > len(records) {return false}
		for offset < finish {
			if at >= len(faces) {return false}
			sides := int(faces[at])
			if sides != 3 && sides != 4 {return false}
			if index + sides - 2 > triangles {return false}
			for _ in 0 ..< sides - 2 {mat.faces[index] = texture; index += 1}
			at += 1 + 4 * sides
			offset += 4 + 4 * sides
		}
		if offset != finish {return false}
	}
	return index == triangles && at == len(faces)
}

Proxy_Face :: -2
