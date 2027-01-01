// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
bounded_satellite_blit :: proc(t: ^testing.T) {
	view := Region{246, 76, 918, 796}
	for zoom in ([4]f64{0.125, 1, 12, 64}) {
		unit := zoom * 8
		origin := [2]f64{-3893 * zoom, -17158 * zoom}
		src, dst, ok := map_crop(view, origin, 3840, unit)
		testing.expect(
			t,
			ok && dst.w <= f32(view.w) + 2 * f32(unit) && dst.h <= f32(view.h) + 2 * f32(unit),
		)
		testing.expect(
			t,
			dst.x <= 246 && dst.x + dst.w >= 1164 && dst.y <= 76 && dst.y + dst.h >= 872,
		)
		testing.expect(
			t,
			f64(dst.x) == origin.x + f64(src.x) * unit &&
			f64(dst.y) == origin.y + f64(src.y) * unit,
		)
	}
	_, _, visible := map_crop(view, {2000, 2000}, 3840, 1)
	testing.expect(t, !visible)
}
