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

@(test)
carrier_rotation :: proc(t: ^testing.T) {
	s: Scenery
	s.data.carrier.enabled = true
	for &slot, i in s.data.carrier.slots {slot = 10 + i}
	s.camera.distance = 480
	testing.expect(t, !placement_coarse(&s, {slot = 10}, 640))
	testing.expect(t, !placement_coarse(&s, {slot = 28}, 320))
	testing.expect(t, placement_coarse(&s, {slot = 29}, 320))
	s.camera.distance = 1450
	testing.expect(t, placement_coarse(&s, {slot = 12}, 1150))
	pose := placement_pose({angles = {0, 1.570796327, 0}, position = {500, 0, 500}})
	island := carrier_position(pose, {-30, 25, 105})
	testing.expect(t, abs(island.x - 605) < 0.001 && abs(island.z - 530) < 0.001 && island.y == 25)
}

@(test)
flight_deck_decals :: proc(t: ^testing.T) {
	shape: Shape
	defer delete(shape.geometry.faces)
	defer delete(shape.geometry.vertices)
	append(&shape.geometry.faces, [3]int{0, 1, 2}, [3]int{2, 3, 0})
	resize(&shape.geometry.vertices, 4)
	shape.materials.paths = []string{"carrier_01_tarmacdecals_01_co.paa"}
	shape.materials.faces = []int{0, 0}
	carrier_deck(&shape)
	for corner in shape.geometry.vertices {testing.expect(t, corner.y == 0.035)}
	pixels: [4]u8
	testing.expect(t, prepare_texture({pixels = pixels[:]}, shape.materials.paths[0]))
	testing.expect(t, pixels[3] == 0)
}
