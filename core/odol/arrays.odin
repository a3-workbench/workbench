// SPDX-License-Identifier: MPL-2.0
package odol

import "../mesh"
import "../paa"

// ODOL 73 uses an explicit storage byte even on small arrays.
array :: proc(input: ^[]u8, dst: []u8) -> bool {
	if len(input^) < 1 {return false}
	raw := input^[1:]
	switch input^[0] {
	case 0:
		if len(raw) < len(dst) {return false}
		copy(dst, raw[:len(dst)])
		input^ = raw[len(dst):]
	case 2:
		used := paa.unpack_stream(raw, dst)
		if used <= 0 {return false}
		input^ = raw[used:]
	case:
		return false
	}
	return true
}

skip_fill :: proc(input: ^[]u8, scratch: []u8, n: int) -> bool {
	if len(input^) < 5 || word(input^, 0) != n {return false}
	mode := input^[4]
	input^ = input^[5:]
	if mode == 0 {return array(input, scratch[:n * 4])}
	if mode != 1 || len(input^) < 4 {return false}
	for i in 0 ..< n {copy(scratch[i * 4:i * 4 + 4], input^[:4])}
	input^ = input^[4:]
	return true
}

vertices :: proc(
	m: ^mesh.Mesh,
	data: []u8,
	n: int,
	center: mesh.Point,
	materials: ^Materials,
) -> bool {
	input := data
	scratch := make([]u8, n * 12)
	defer delete(scratch)
	if !skip_fill(&input, scratch, n) {return false}
	sets := 1
	for i := 0; i < sets; i += 1 {
		if len(input) < 16 {return false}
		bounds := input[:16]
		input = input[16:]
		if !skip_fill(&input, scratch, n) {return false}
		if i == 0 {
			if materials != nil {coordinates(materials, bounds, scratch, n)}
			if len(input) < 4 {return false}
			sets = word(input, 0)
			if sets < 1 || sets > 8 {return false}
			input = input[4:]
		} else if i == 1 && materials != nil {
			extra: Materials
			coordinates(&extra, bounds, scratch, n)
			materials.secondary = extra.uv
		}
	}
	if len(input) < 4 || word(input, 0) != n {return false}
	input = input[4:]
	if !array(&input, scratch) || len(input) < 5 || word(input, 0) != n {return false}
	m.vertices = make([dynamic]mesh.Point, 0, n)
	lo, hi := vector(scratch, 0), vector(scratch, 0)
	for i in 0 ..< n {
		p := vector(scratch, i * 12)
		if !finite(p) {return false}
		for j in 0 ..< 3 {lo[j] = min(lo[j], p[j]); hi[j] = max(hi[j], p[j])}
		append(&m.vertices, p + center)
	}
	m.size = hi - lo
	return max(m.size.x, m.size.y, m.size.z) > 0
}

// A memory face uses a four-byte count, but its on-disk count is one
// byte. Validate both sizes, the zero marker and each index. This skips
// material records without trusting their variable-length path contents.
polygons :: proc(m: ^mesh.Mesh, data: []u8, n: int, materials: ^Materials) -> bool {
	for i in 0 ..< len(data) - 23 {
		if data[i + 8] != 0 ||
		   data[i + 9] != 0 ||
		   (data[i + 10] != 3 && data[i + 10] != 4) {continue}
		count, size := word(data, i), word(data, i + 4)
		if count < 1 ||
		   count > Max_Faces ||
		   size < count * 16 ||
		   size > count * 20 ||
		   size % 4 != 0 {continue}
		end := i + 10 + size - 3 * count
		if end + 4 > len(data) || word(data, end) > count {continue}
		at := i + 10
		m.faces = make([dynamic][3]int, 0, size / 4 - 3 * count)
		for _ in 0 ..< count {
			if at >= end {return false}
			sides := int(data[at])
			at += 1
			if (sides != 3 && sides != 4) || at + 4 * sides > end {return false}
			q: [4]int
			for j in 0 ..< sides {
				q[j] = word(data, at)
				if q[j] >= n {return false}
				at += 4
			}
			append(&m.faces, [3]int{q[0], q[1], q[2]})
			if sides == 4 {append(&m.faces, [3]int{q[0], q[2], q[3]})}
		}
		if at != end {return false}
		if materials != nil {
			if len(materials.uv) != n ||
			   !textures(materials, data[:i]) ||
			   !sections(materials, data[i + 10:end], data[end:], len(m.faces)) {
				destroy_materials(materials)
			} else {
				bind_layer(materials, data[:i], data[end:])
				bind_sections(materials, data[:i])
				remove_proxies(m, materials)
			}
		}
		return true
	}
	return false
}

// Keep texture IDs and triangles in lockstep for color, picking and shadow passes.
remove_proxies :: proc(m: ^mesh.Mesh, mat: ^Materials) {
	kept := 0
	for tex, i in mat.faces {
		if tex == Proxy_Face {continue}
		m.faces[kept] = m.faces[i]
		mat.faces[kept] = tex
		kept += 1
	}
	resize(&m.faces, kept)
	mat.faces = mat.faces[:kept]
}
