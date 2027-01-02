// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:testing"

@(test)
window_georeference :: proc(t: ^testing.T) {
	w := Window_Source {
		layout = {0, 16, 480, 7680},
		metres = 2,
	}
	key, side, origin := window_bounds(&w, {15360, 0})
	testing.expect(t, side == 1280 && key == [2]int{6400, 0} && origin == [2]f64{12800, 0})
	_, invalid, _ := window_bounds(&w, {-1, 50})
	testing.expect_value(t, invalid, 0)
	// A nearby camera move must reuse the same decoded window.
	a, _, _ := window_bounds(&w, {6000, 8000})
	b, _, _ := window_bounds(&w, {6010, 8005})
	testing.expect_value(t, a, b)
}

@(test)
window_crosses_seam :: proc(t: ^testing.T) {
	out := new_ocean(4)
	defer delete(out.pixels)
	img := new_ocean(8)
	defer delete(img.pixels)
	for y in 0 ..< 8 {
		for x in 0 ..< 8 {img.pixels[(y * 8 + x) * 4] = u8(10 * y + x)}
	}
	m := Mosaic{0, 1, 6, 12}
	for y in 0 ..< 2 {
		for x in 0 ..< 2 {copy_window(out, img, m, x * 6 - 4, y * 6 - 4)}
	}
	for y, row in ([4]u8{50, 60, 10, 20}) {
		for x, col in ([4]u8{5, 6, 1, 2}) {
			testing.expect_value(t, out.pixels[(row * 4 + col) * 4], y + x)
		}
	}
}
