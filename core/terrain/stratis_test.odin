// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:os"
import "core:testing"

@(test)
stratis_gutters :: proc(t: ^testing.T) {
	src := new_ocean(512)
	defer delete(src.pixels)
	dst := new_ocean(992)
	defer delete(dst.pixels)
	src.pixels[4 * (8 * 512 + 8)] = 55
	src.pixels[4 * (503 * 512 + 503)] = 99
	blit(dst, src, 1, 1, 1, 992)
	testing.expect(t, dst.pixels[4 * (496 * 992 + 496)] == 55)
	testing.expect(t, dst.pixels[len(dst.pixels) - 4] == 99)
}

@(test)
stratis_installed :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_STRATIS", context.temp_allocator)
	if root == "" {return}
	img, err := load_stratis(root)
	defer delete(img.pixels)
	testing.expect_value(t, err, "")
	testing.expect_value(t, img.width, 3968)
	h, reason := load_stratis_heights(root)
	defer delete(h)
	testing.expect_value(t, reason, "")
	if len(h) != STRATIS_SIDE * STRATIS_SIDE {testing.expect(t, false); return}
	testing.expect(t, h[0] < 0 && h[1024 * STRATIS_SIDE + 1024] > 0)
	shade_water(img, h, STRATIS_SIDE)
}
