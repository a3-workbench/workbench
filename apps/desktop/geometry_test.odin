// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/raster"
import "core:testing"

@(test)
world_pose :: proc(t: ^testing.T) {
	c := Relief_Camera {
		eye      = {100, 200},
		altitude = 7,
		forward  = {0, 1},
		right    = {1, 0},
		cosine   = 1,
		focal    = 32,
		half_w   = 32,
		half_h   = 32,
	}
	f: raster.Frame
	defer raster.destroy(&f)
	testing.expect(t, raster.begin(&f, 64, 64))
	m: mesh.Mesh
	defer mesh.destroy(&m)
	append(&m.vertices, mesh.Point{-1, -1, 0}, mesh.Point{1, -1, 0}, mesh.Point{0, 1, 0})
	append(&m.faces, [3]int{0, 1, 2})
	pose := Placement{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}, {100, 7, 204}}
	testing.expect(t, visible_sphere(&c, pose[3], 2))
	testing.expect(t, !visible_sphere(&c, {100, 7, 196}, 2))
	testing.expect(t, !visible_sphere(&c, {120, 7, 204}, 2))
	scratch: [3]Projected
	draw_geometry(&f, &c, &m, pose, scratch[:], 4, {130, 140, 150, 255})
	testing.expect(t, f.ids[32 * 64 + 32] == 4)
	// A nearer, transparent terrain fragment occludes half the projected object.
	terrain_depth(&f, {-64, -64, 2, 0, 0, 0}, {0, -64, 2, 0, 0, 0}, {0, 64, 2, 0, 0, 0})
	testing.expect(t, f.ids[32 * 64 + 30] == 0 && f.ids[32 * 64 + 34] == 4)
}
