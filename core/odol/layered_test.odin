// SPDX-License-Identifier: MPL-2.0
package odol

import "core:testing"

@(test)
layered_rock :: proc(t: ^testing.T) {
	name :: "rock.rvmat"
	texture :: "demo/stone_co.paa"
	version :: 8 + len(name) + 1
	stages :: version + 137
	transforms :: stages + 15 * 10 + len(texture)
	data: [transforms + 52]u8
	put(data[:], 4, 1)
	copy(data[8:], name)
	put(data[:], version, 11)
	put(data[:], stages - 8, 15)
	put(data[:], stages - 4, 1)
	copy(data[stages + 4:], texture)
	put(data[:], transforms, 1)
	put(data[:], transforms + 4, 0x40400000)
	put(data[:], transforms + 20, 0x40000000)
	for i in 0 ..< len(data) {
		path, _ := diffuse_layer(data[:i])
		testing.expect(t, path == "")
		delete(path)
	}
	record: [34]u8
	record[0], record[24], record[25] = 1, 255, 255
	m := Materials {
		uv    = make([][2]f32, 1),
		faces = make([]int, 1),
	}
	defer destroy_materials(&m)
	m.uv[0] = {0.25, 0.5}
	m.faces[0] = -1
	record[30] = 1
	bind_layer(&m, data[:], record[:])
	testing.expect(t, len(m.paths) == 0 && m.faces[0] == -1)
	record[30] = 0
	bind_layer(&m, data[:], record[:])
	testing.expect(t, len(m.paths) == 1 && m.paths[0] == "demo\\stone_co.paa")
	testing.expect(t, m.faces[0] == 0 && m.uv[0] == [2]f32{0.75, 1})
}
