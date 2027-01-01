// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:os"
import "core:testing"

@(test)
detail_alignment :: proc(t: ^testing.T) {
	x, y, ok := detail_origin(0, 0)
	testing.expect(t, ok && x == 0 && y == 60)
	x, y, ok = detail_origin(30720, 30720)
	testing.expect(t, ok && x == 60 && y == 0)
	x, y, ok = detail_origin(15360, 15360)
	testing.expect(t, ok && x == 30 && y == 30)
	x, y, ok = detail_origin(3893, 13562)
	testing.expect(t, ok && x == 6 && y == 34)
	_, _, ok = detail_origin(-1, 100)
	testing.expect(t, !ok)
}

@(test)
installed_detail :: proc(t: ^testing.T) {
	path := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if path == "" {return}
	d: Detail
	defer destroy_detail(&d)
	// The first window crosses all four archive boundaries. Shift one tile
	// east, then jump to Kavala and compare with independent single tiles.
	for p in ([3][2]f64{{15360, 15360}, {15840, 15360}, {3893, 13562}}) {
		img, sw, ok := detail_image(&d, path, p.x, p.y)
		defer delete(img.pixels)
		testing.expect(t, ok && img.width == 1920 && img.height == 1920)
		if !ok {return}
		x, y, _ := detail_origin(p.x, p.y)
		testing.expect(t, sw.x == f64(x * CELL) && sw.y == f64(WORLD_SIZE - (y + 4) * CELL))
		for offset in ([2]int{0, 3}) {
			single, err := load_tile(path, x + offset, y + offset)
			defer delete(single.pixels)
			testing.expect_value(t, err, "")
			if err != "" {return}
			for row in 0 ..< CELL {
				i := 4 * ((offset * CELL + row) * img.width + offset * CELL)
				j := 4 * row * CELL
				if string(img.pixels[i:i + 4 * CELL]) != string(single.pixels[j:j + 4 * CELL]) {
					testing.expect(t, false, "detail tile does not match standalone mip")
					return
				}
			}
		}
	}
}
