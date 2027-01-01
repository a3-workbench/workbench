// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:testing"

@(test)
directional_occlusion :: proc(t: ^testing.T) {
	s := Sun_Map {
		origin = {-32, -32},
		scale  = 1,
		active = true,
	}
	defer raster.destroy(&s.frame)
	testing.expect(t, raster.begin(&s.frame, 64, 64))
	raster.triangle(&s.frame, {12, 12, 1030}, {60, 12, 1030}, {12, 60, 1030}, 1, {})
	testing.expect(t, sun_occlusion(&s, {0, 0, 0}) == 1)
	testing.expect(t, sun_occlusion(&s, {0, 6, 0}) == 0)
	testing.expect(t, sun_occlusion(&s, {12, 0, 12}) == 0)
	testing.expect(t, sun_occlusion(&s, {0, 0, 80}) == 0)
}
