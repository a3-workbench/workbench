// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:testing"

@(test)
contact_limits :: proc(t: ^testing.T) {
	f: raster.Frame
	defer raster.destroy(&f)
	testing.expect(t, raster.begin(&f, 20, 20))
	for &d in f.depth {d = 0.1}
	testing.expect(t, contact_shade(&f, 10, 10, 10, 480) == 0)
	f.depth[204] = 1 / 9.8
	testing.expect(t, contact_shade(&f, 10, 10, 10, 480) > 0)
	f.depth[204] = 1 / 3.0
	testing.expect(t, contact_shade(&f, 10, 10, 10, 480) == 0)
	testing.expect(t, sky_colour(0).r > sky_colour(1).r)
}
