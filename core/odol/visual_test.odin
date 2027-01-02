// SPDX-License-Identifier: MPL-2.0
package odol

import "../mesh"
import "core:testing"

put :: proc(data: []u8, i, n: int) {
	for j in 0 ..< 4 {data[i + j] = u8(n >> uint(j * 8))}
}

quad :: proc() -> [1024]u8 {
	d: [1024]u8
	copy(d[:4], transmute([]u8)string("ODOL"))
	put(d[:], 4, 73)
	put(d[:], 13, 2)
	one :: 0x3f800000
	put(d[:], 17, one)
	put(d[:], 21, 0x40000000)
	put(d[:], 25 + 104, one)
	for x, i in ([]int{400, 350, 1024, 400}) {put(d[:], 256 + i * 4, x)}
	put(d[:], 412, 4)
	put(d[:], 490, 1)
	put(d[:], 494, 20)
	d[500] = 4
	for i in 0 ..< 4 {put(d[:], 501 + i * 4, i)}
	put(d[:], 517, 1)
	put(d[:], 800, 219)
	put(d[:], 804, 4)
	d[808] = 1
	put(d[:], 829, 4)
	d[833] = 1
	put(d[:], 838, 1)
	put(d[:], 842, 4)
	for i in ([]int{12, 24, 28, 40}) {put(d[:], 847 + i, one)}
	put(d[:], 895, 4)
	return d
}

@(test)
visual_geometry :: proc(t: ^testing.T) {
	data := quad()
	m, ok := parse(data[:])
	defer mesh.destroy(&m)
	testing.expect(t, ok)
	if !ok {return}
	testing.expect(t, m.size == mesh.Point{1, 1, 0})
	testing.expect(t, len(m.vertices) == 4 && m.vertices[2] == mesh.Point{2, 1, 0})
	testing.expect(t, len(m.faces) == 2 && m.faces[1] == [3]int{0, 2, 3})
	s, valid := scenery(data[:], 1)
	defer mesh.destroy(&s)
	testing.expect(t, valid && s.vertices[2] == mesh.Point{1, 1, 0})
}

@(test)
malformed :: proc(t: ^testing.T) {
	data := quad()
	for i in 0 ..< len(data) {
		m, ok := parse(data[:i])
		mesh.destroy(&m)
		testing.expect(t, !ok)
	}
	for offset in ([]int{0, 4, 13, 17, 129, 256, 260, 264, 268, 400, 404, 408, 412, 490, 494, 500, 501, 800, 804, 808, 829, 833, 838, 842, 846, 847, 895}) {
		bad := data
		put(bad[:], offset, 0xffffffff)
		m, ok := parse(bad[:])
		mesh.destroy(&m)
		testing.expect(t, !ok)
	}
}

@(test)
material_mapping :: proc(t: ^testing.T) {
	data := quad()
	put(data[:], 468, 1)
	copy(data[472:], transmute([]u8)string("A3/Test.PAA"))
	put(data[:], 525, 20)
	put(data[:], 551, 2)
	put(data[:], 821, 0x3f800000)
	put(data[:], 825, 0x3f800000)
	put(data[:], 834, 0x7fff8001)
	mat: Materials
	m, ok := parse(data[:], &mat)
	defer mesh.destroy(&m)
	defer destroy_materials(&mat)
	testing.expect(t, ok)
	testing.expect(t, len(mat.uv) == 4 && mat.uv[0] == [2]f32{0, 1})
	testing.expect(t, len(mat.faces) == 2 && mat.faces[0] == 0 && mat.faces[1] == 0)
	testing.expect(t, len(mat.paths) == 1 && mat.paths[0] == "a3\\test.paa")
	testing.expect(t, texture_name("../outside.paa") == "")
	// Invalid ranges discard the optional binding while preserving geometry.
	put(data[:], 525, 19)
	fallback: Materials
	g, valid := parse(data[:], &fallback)
	defer mesh.destroy(&g)
	defer destroy_materials(&fallback)
	testing.expect(
		t,
		valid &&
		len(g.faces) == 2 &&
		fallback.uv == nil &&
		fallback.paths == nil &&
		fallback.faces == nil,
	)
}

@(test)
proxy_face_removal :: proc(t: ^testing.T) {
	m: mesh.Mesh
	defer mesh.destroy(&m)
	append(&m.faces, [3]int{0, 1, 2}, [3]int{2, 3, 4}, [3]int{1, 4, 2})
	mat := Materials {
		faces = make([]int, 3),
	}
	defer destroy_materials(&mat)
	mat.faces[0], mat.faces[1], mat.faces[2] = Proxy_Face, 0, -1
	remove_proxies(&m, &mat)
	testing.expect(t, len(m.faces) == 2 && m.faces[0] == [3]int{2, 3, 4})
	testing.expect(t, len(mat.faces) == 2 && mat.faces[0] == 0 && mat.faces[1] == -1)
}

@(test)
unordered_lod_directory :: proc(t: ^testing.T) {
	data: [512]u8
	// The second resolution follows the first. A third precedes both.
	for offset, i in ([6]int{300, 400, 200, 400, 500, 300}) {put(data[:], 80 + i * 4, offset)}
	testing.expect(t, directory(data[:], 48, 3) == 80)
	put(data[:], 88, 201)
	put(data[:], 100, 299)
	testing.expect(t, directory(data[:], 48, 3) == -1)
}

@(test)
empty_proxy_slot :: proc(t: ^testing.T) {
	raw: [48]u8
	put(raw[:], 0, 1)
	put(raw[:], 8, 16)
	put(raw[:], 26, 0x1000c000)
	put(raw[:], 30, 0xffffffff)
	faces: [13]u8
	faces[0] = 3
	m := Materials {
		paths = make([]string, 1),
	}
	defer destroy_materials(&m)
	testing.expect(t, sections(&m, faces[:], raw[:], 1) && m.faces[0] == Proxy_Face)
}
