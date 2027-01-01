// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:testing"

count_rows :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	for y in first ..< end {
		s.canvas.ids[y * s.canvas.width] += 1
	}
}

@(test)
row_pass_coverage :: proc(t: ^testing.T) {
	s: Scenery
	defer raster.destroy(&s.canvas)
	defer stop_rows(&s)
	c: Relief_Camera
	for height in ([4]int{20, 481, 503, 17}) {
		testing.expect(t, raster.begin(&s.canvas, 400, height))
		for pass in 1 ..= 3 {
			world_rows(&s, &c, count_rows)
			for y in 0 ..< height {
				testing.expect(t, s.canvas.ids[y * 400] == u32(pass))
			}
		}
	}
}
