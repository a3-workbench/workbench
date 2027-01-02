// SPDX-License-Identifier: MPL-2.0
package raster

import "core:testing"

@(test)
depth_order :: proc(t: ^testing.T) {
	f: Frame
	defer destroy(&f)
	testing.expect(t, !begin(&f, 8192, 8192))
	for reverse in 0 ..< 2 {
		testing.expect(t, begin(&f, 64, 64))
		for step in 0 ..< 2 {
			if reverse == step {
				triangle(&f, {0, 0, 0.1}, {64, 0, 0.1}, {0, 64, 0.1}, 0, {})
			} else {
				triangle(&f, {0, 0, 0.2}, {64, 0, 0.01}, {0, 64, 0.2}, 7, {12, 45, 123, 255})
			}
		}
		testing.expect(t, f.ids[8 * 64 + 5] == 7 && f.pixels[8 * 64 + 5].a == 255)
		testing.expect(t, f.ids[8 * 64 + 42] == 0 && f.pixels[8 * 64 + 42].a == 0)
	}
}

@(test)
near_plane :: proc(t: ^testing.T) {
	f: Frame
	defer destroy(&f)
	testing.expect(t, begin(&f, 32, 32))
	surface(&f, {-24, -24, 0}, {24, -24, 2}, {0, 24, 2}, 5, {})
	testing.expect(t, f.ids[16 * 32 + 16] == 5)
	testing.expect(t, begin(&f, 32, 32))
	surface(&f, {-24, -24, 0}, {24, -24, 0}, {0, 24, 0}, 6, {})
	for id in f.ids {testing.expect(t, id == 0)}
}

@(test)
cutout :: proc(t: ^testing.T) {
	f: Frame
	defer destroy(&f)
	testing.expect(t, begin(&f, 32, 32))
	pixels := [8]u8{55, 89, 26, 255, 130, 75, 29, 0}
	m := Material {
		image = {width = 2, height = 1, pixels = pixels[:]},
		uv = {{0, 0}, {1, 0}, {0, 0}},
		brightness = 1,
	}
	triangle(&f, {0, 0, 1}, {32, 0, 0.5}, {0, 32, 1}, 2, {}, &m)
	// At x=18 the affine u would select a transparent texel, but perspective
	// correction moves it into the opaque half.
	testing.expect(t, f.ids[18] == 2 && f.pixels[18].g == 89)
	testing.expect(t, f.ids[25] == 0 && f.depth[25] == 0)
}

@(test)
clutter_picking :: proc(t: ^testing.T) {
	f: Frame
	defer destroy(&f)
	testing.expect(t, begin(&f, 32, 32))
	f.ids[0] = 42
	budget := f.remaining
	triangle(&f, {0, 0, 0.2}, {24, 0, 0.2}, {0, 24, 0.2}, Clutter_ID, {12, 89, 45, 255})
	testing.expect(t, f.ids[0] == 42 && f.depth[0] > 0 && f.remaining < budget)
}
