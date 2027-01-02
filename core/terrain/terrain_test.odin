// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "core:testing"

@(test)
satellite_grid :: proc(t: ^testing.T) {
	x, y, ok := tile_name("s_003_061_lco.paa")
	testing.expect(t, ok && x == 3 && y == 61)
	for name in ([]string{"", "m_003_061_lca.paa", "s_064_001_lco.paa", "s_0ab_001_lco.paa"}) {
		_, _, accepted := tile_name(name)
		testing.expect(t, !accepted)
	}
	_, reason := load_altis("", 0)
	testing.expect(t, reason != "")
	_, reason = load_tile("", -1, 5)
	testing.expect(t, reason != "")
}

@(test)
crop_gutter :: proc(t: ^testing.T) {
	src := new_ocean(32)
	defer delete(src.pixels)
	dst := new_ocean(60)
	defer delete(dst.pixels)
	src.pixels[0] = 255
	src.pixels[(32 + 1) * 4] = 1
	src.pixels[(30 * 32 + 30) * 4] = 2
	blit(dst, src, 1, 0, 4)
	testing.expect(t, dst.pixels[30 * 4] == 1)
	testing.expect(t, dst.pixels[(29 * 60 + 59) * 4] == 2)
	testing.expect(t, dst.pixels[0] == 77)
}

@(test)
tree_bounds :: proc(t: ^testing.T) {
	node: [67]u8
	node[0] = 1
	for n in 0 ..< len(node) {
		view := node[:n]
		testing.expect(t, !skip_tree(&view))
	}
	view := node[:]
	testing.expect(t, skip_tree(&view) && len(view) == 0)
	node[1] = 1
	view = node[:]
	testing.expect(t, !skip_tree(&view))
	testing.expect(t, height_stream(node[:]) == nil)
}

@(test)
lzo_boundaries :: proc(t: ^testing.T) {
	bytes := []u8{20, 1, 2, 3, 17, 0, 0, 20, 4, 5, 6, 17, 0, 0}
	out: [3]u8
	size := paa.unpack_stream(bytes, out[:])
	testing.expect(t, size == 7 && out == [3]u8{1, 2, 3})
	testing.expect(t, paa.unpack_stream(bytes[size:], out[:]) == 7 && out == [3]u8{4, 5, 6})
	testing.expect(t, paa.unpack_stream(bytes[:6], out[:]) == 0)
	testing.expect(t, paa.unpack_stream(bytes, out[:2]) == 0)
}

@(test)
ocean_orientation :: proc(t: ^testing.T) {
	heights := make([]f32, HEIGHT_COUNT)
	defer delete(heights)
	image := new_ocean(2)
	defer delete(image.pixels)
	heights[3072 * HEIGHT_SIDE + 1024] = -100
	shade_water(image, heights)
	testing.expect(
		t,
		image.pixels[0] < 32 && image.pixels[1] < image.pixels[2] && image.pixels[3] == 255,
	)
	testing.expect(t, image.pixels[4] == 77 && image.pixels[8] == 77 && image.pixels[12] == 77)
}
