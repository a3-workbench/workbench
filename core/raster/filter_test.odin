// SPDX-License-Identifier: MPL-2.0
package raster

import "core:testing"

@(test)
linear_repeat :: proc(t: ^testing.T) {
	pixels := [8]u8{200, 32, 0, 255, 0, 32, 200, 255}
	m := Material {
		image = {width = 2, height = 1, pixels = pixels[:]},
		brightness = 1,
		linear = true,
	}
	testing.expect(t, sample(&m, {0.25, 0.5}) == Pixel{200, 32, 0, 255})
	testing.expect(t, sample(&m, {1, 0.5}) == Pixel{100, 32, 100, 255})
	testing.expect(t, sample(&m, {-0.25, 0.5}) == Pixel{0, 32, 200, 255})
	pixels[7] = 0
	testing.expect(t, sample(&m, {0.75, 0.5}).a == 0)
}
