// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/paa"
import "core:testing"

@(test)
gpu_mesh_batching :: proc(t: ^testing.T) {
	b: GPU_Batch
	defer gpu_free_batch(&b)
	s := Shape {
		color  = {255, 0, 0, 255},
		radius = 2,
	}
	defer gpu_free_mesh(&s)
	m := &s.geometry
	defer mesh.destroy(m)
	append(&m.vertices, mesh.Point{-1, -1, 0}, mesh.Point{1, -1, 0}, mesh.Point{0, 1, 0})
	append(&m.faces, [3]int{0, 1, 2}, [3]int{2, 1, 0})
	uv := [3][2]f32{{0, 0}, {1, 0}, {0, 1}}
	materials := [2]int{0, -1}
	s.materials.uv = uv[:]
	s.materials.faces = materials[:]
	pixels := [4]u8{0, 128, 0, 255}
	images := [1]paa.Image{{1, 1, pixels[:]}}
	s.textures = images[:]
	pose := Placement{{2, 0, 0}, {0, 2, 0}, {0, 0, 2}, {0, 0, 5}}
	gpu_instance(&b, &s, pose, 1)
	pose[3].z = 3
	gpu_instance(&b, &s, pose, 2)
	draws := gpu_finish_batch(&b)
	testing.expect(t, len(draws) == 2)
	for draw in draws {
		testing.expect(t, len(draw.instances) == 2 && len(draw.vertices) == 3)
	}
	testing.expect(t, draws[0].instances[0].color == [4]f32{1, 0, 0, 1})
	testing.expect(t, draws[1].instances[0].color == [4]f32{1, 1, 1, 1})
	testing.expect(t, draws[1].vertices[0].normal.z == 1 && draws[1].vertices[1].uv.x == 1)
	testing.expect(t, draws[1].image.width == 1)
	nearest, depth := gpu_pick_objects(&b, {}, {0, 0, 1}, 6)
	testing.expect(t, nearest == 2 && abs(depth - 1.0 / 3) < 1e-5)
	behind, _ := gpu_pick_objects(&b, {}, {0, 0, 1}, 2)
	testing.expect(t, behind == 0)
	key := draws[0].key
	gpu_instance(&b, &s, pose, 3)
	draws = gpu_finish_batch(&b)
	testing.expect(t, draws[0].key == key && len(draws[0].instances) == 1)
	gpu_finish_batch(&b)
	testing.expect(t, s.gpu_mesh == nil)

	gpu_instance(&b, &s, pose, 3)
	draws = gpu_finish_batch(&b)
	testing.expect(t, draws[0].key == key)
	gpu_finish_batch(&b)

	// Reusing an evicted slot gives new keys and honors alpha cutouts.
	s.gpu_key = 0
	materials[1] = 0
	s.cutouts[0] = true
	pixels[3] = 0
	gpu_instance(&b, &s, pose, 4)
	draws = gpu_finish_batch(&b)
	testing.expect(t, len(draws) == 1 && draws[0].key > key + 1)
	through, _ := gpu_pick_objects(&b, {}, {0, 0, 1}, 6)
	testing.expect(t, through == 0)
}

@(test)
cutaway_picks_lower_surface :: proc(t: ^testing.T) {
	b := GPU_Batch {
		section = 7,
		ceiling = 2.25,
	}
	defer gpu_free_batch(&b)
	s := Shape {
		radius = 8,
	}
	defer gpu_free_mesh(&s)
	m := &s.geometry
	defer mesh.destroy(m)
	for y, i in ([2]f32{0, 4}) {
		append(&m.vertices, mesh.Point{-1, y, -1}, mesh.Point{0, y, 1}, mesh.Point{1, y, -1})
		append(&m.faces, [3]int{3 * i, 3 * i + 1, 3 * i + 2})
	}
	pose := Placement{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}, {}}
	gpu_instance(&b, &s, pose, 7)
	pose[3].x = 5
	gpu_instance(&b, &s, pose, 8)
	draws := gpu_finish_batch(&b)
	testing.expect(t, draws[0].instances[0].color.a == 2 && draws[0].instances[1].color.a == 1)
	floor, z := gpu_pick_objects(&b, {0, 6, 0}, {0, -1, 0}, 20)
	roof, r := gpu_pick_objects(&b, {5, 6, 0}, {0, -1, 0}, 20)
	testing.expect(t, floor == 7 && abs(z - 1.0 / 6) < 0.0001)
	testing.expect(t, roof == 8 && r == 0.5)
}
