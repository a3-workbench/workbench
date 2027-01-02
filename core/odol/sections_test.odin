// SPDX-License-Identifier: MPL-2.0
package odol

import "core:testing"

@(test)
mixed_material_sections :: proc(t: ^testing.T) {
	// One direct texture and two embedded materials. Only the second record
	// supplies a diffuse layer. Its section must not override the direct one.
	name :: "wall.rvmat"
	path :: "kit/plaster_co.paa"
	first :: 4 + len("glass.paa") + 1 + 4
	second :: first + len(name) + 1 + 137 + 10
	version :: second + len(name) + 1
	stages :: version + 137
	transforms :: stages + 15 * 10 + len(path)
	data: [transforms + 52]u8
	put(data[:], 0, 1)
	copy(data[4:], "glass.paa")
	put(data[:], first - 4, 2)
	copy(data[first:], name)
	put(data[:], first + len(name) + 1, 11)
	copy(data[second:], name)
	put(data[:], version, 11)
	put(data[:], stages - 8, 15)
	put(data[:], stages - 4, 1)
	copy(data[stages + 4:], path)
	put(data[:], transforms, 1)
	put(data[:], transforms + 4, 0x3f800000)
	put(data[:], transforms + 20, 0x3f800000)
	for n in first ..= len(data) {
		mat: Materials
		defer destroy_materials(&mat)
		testing.expect(t, textures(&mat, data[:n]))
		mat.faces = make([]int, 4)
		initial := [4]int{0, Layer_Face, Layer_Face - 1, Proxy_Face}
		copy(mat.faces, initial[:])
		bind_sections(&mat, data[:n])
		testing.expect(t, mat.faces[0] == 0 && mat.faces[1] == -1 && mat.faces[3] == Proxy_Face)
		if n == len(data) {
			testing.expect(
				t,
				mat.faces[2] == 1 && len(mat.paths) == 2 && mat.paths[1] == "kit\\plaster_co.paa",
			)
		} else {testing.expect(t, mat.faces[2] == -1 && len(mat.paths) == 1)}
	}
}
