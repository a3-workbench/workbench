// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mesh"
import "../../core/odol"
import "core:fmt"
import "core:os"
import "core:testing"

@(test)
rest_pose :: proc(t: ^testing.T) {
	m: mesh.Mesh
	defer mesh.destroy(&m)
	append(
		&m.vertices,
		mesh.Point{0.69, -0.04, 0.04},
		mesh.Point{-0.69, -0.04, 0.04},
		mesh.Point{0.19, -0.5, 0.0},
	)
	relax_uniform(&m)
	testing.expect(t, m.vertices[0].x < 0.33 && m.vertices[0].y < -0.18)
	testing.expect(t, m.vertices[1].x == -m.vertices[0].x)
	testing.expect(t, m.vertices[2] == mesh.Point{0.19, -0.5, 0})
}

@(test)
installed_jets :: proc(t: ^testing.T) {
	path := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if path == "" ||
	   !os.is_file(fmt.tprintf("%s/Jets/Addons/boat_f_jets.pbo", os.dir(path))) {return}
	idx := library.open(path)
	defer library.destroy(&idx)
	library.mount_expansions(&idx, path)
	library.load_classes(&idx)
	c := load_carrier(&idx)
	testing.expect(t, c.enabled)
	if !c.enabled {return}
	testing.expect(t, abs(c.offsets[0].z - c.offsets[15].z) > 200)
	for slot in c.slots {check_vehicle(t, &idx, slot)}
	for name in ([3]string{"B_Heli_Transport_01_F", "B_Plane_Fighter_01_F", "B_MBT_01_cannon_F"}) {
		slot, found := library.model_slot(&idx, name)
		testing.expect(t, found, name)
		if found {check_vehicle(t, &idx, slot)}
	}
}

check_vehicle :: proc(t: ^testing.T, idx: ^library.Index, slot: int) {
	data, ok := library.read_model(idx, idx.paths[slot])
	defer delete(data)
	m, valid := odol.parse(data)
	defer mesh.destroy(&m)
	testing.expect(t, ok && valid && len(m.faces) > 100, idx.paths[slot])
}
