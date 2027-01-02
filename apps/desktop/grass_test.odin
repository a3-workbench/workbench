// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:testing"

@(test)
grass_coverage :: proc(t: ^testing.T) {
	p, seed := grass_cell(202, 84)
	again, same := grass_cell(202, 84)
	testing.expect(t, p == again && seed == same && p.x >= 40.4 && p.x < 40.6)
	data := [?]u8{84, 115, 59, 255, 110, 110, 110, 255, 27, 89, 113, 255}
	patch := Patch {
		origin = {40, 16},
		metres = 2,
		image  = {3, 1, data[:]},
	}
	_, grass := grass_tint(&patch, p)
	_, road := grass_tint(&patch, {43, 17})
	_, water := grass_tint(&patch, {45, 17})
	testing.expect(t, grass && !road && !water)
	grid := Terrain_Grid{2, 2, 1}
	samples := [4]f32{3, 3, 3, 3}
	_, flat := grass_root(samples[:], grid, {0, 0})
	samples[1] = 7
	_, steep := grass_root(samples[:], grid, {0, 0})
	samples[0] = -2
	_, submerged := grass_root(samples[:], grid, {0, 0})
	testing.expect(t, flat && !steep && !submerged)
}

@(test)
grass_preserves_selection :: proc(t: ^testing.T) {
	f: raster.Frame
	testing.expect(t, raster.begin(&f, 32, 32))
	defer raster.destroy(&f)
	for &pixel, i in f.pixels {
		pixel = {100, 100, 100, 255}
		f.depth[i] = 0.1
		if i % 32 >= 16 {f.ids[i] = 42}
	}
	draw_tuft(&f, {16, 20, 0.1}, {90, 120, 60, 255}, 12, 1, 537)
	changed := 0
	for pixel, i in f.pixels {
		testing.expect(t, f.depth[i] == 0.1)
		if i % 32 >= 16 {testing.expect(t, f.ids[i] == 42 && pixel.r == 100)}
		if pixel.r != 100 {changed += 1}
	}
	testing.expect(t, changed > 0)
}
