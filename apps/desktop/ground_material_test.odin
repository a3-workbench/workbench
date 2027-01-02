// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/paa"
import "../../core/raster"
import "../../core/terrain"
import "core:fmt"
import "core:os"
import "core:testing"

@(test)
material_blend :: proc(t: ^testing.T) {
	pixels := [8]u8{0, 0, 0, 255, 255, 0, 0, 255}
	image := paa.Image{2, 1, pixels[:]}
	weights := ground_weights(image, {0.5, 0.5})
	testing.expect(t, weights[0] == 0.5 && weights[1] == 0.5)
	pixels[7] = 0
	weights = ground_weights(image, {1, 1})
	testing.expect(t, weights[4] == 1 && weights[1] == 0)
}

@(test)
installed_materials :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	s := new(Scenery)
	defer free(s)
	s.data.archive = library.open(root)
	defer library.destroy(&s.data.archive)
	w := &s.cover.window
	defer terrain.destroy_surfaces(w)
	m := &s.ground_materials
	defer destroy_ground_materials(m)
	defer raster.destroy(&s.canvas)
	if !raster.begin(&s.canvas, 128, 128) {testing.expect(t, false); return}
	last := underwater_view
	defer {underwater_view = last}
	path := fmt.tprintf("%s/map_altis.pbo", root)
	for pos, j in ([2][2]f64{{14300, 16100}, {1300, 22800}}) {
		underwater_view = j == 1
		camera := Relief_Camera {
			eye      = pos,
			radius   = 10,
			forward  = {0, 1},
			right    = {1, 0},
			sine     = 1,
			altitude = 20 if j == 0 else -10,
			half_w   = 64,
			half_h   = 64,
			focal    = 128,
		}
		ok := terrain.prepare_surfaces(w, path, "Altis.wrp", 30720, pos)
		if !ok || !prepare_ground_materials(s, &camera) {testing.expect(t, false); return}
		first := raw_data(m.textures[0][0].image.pixels)
		testing.expect(
			t,
			prepare_ground_materials(s, &camera) &&
			raw_data(m.textures[0][0].image.pixels) == first,
		)
		for &depth in s.canvas.depth {depth = 0.1}
		for &pixel in s.canvas.pixels {pixel = {}}
		paint_materials(s, &camera, 0, 128)
		painted := 0
		for p in s.canvas.pixels {if p.a != 0 {painted += 1}}
		testing.expect(t, m.count > 0 && m.count <= 20)
		testing.expect(t, painted > 8192)
	}
}
