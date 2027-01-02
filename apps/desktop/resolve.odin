// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"

resolve_frame :: proc(s: ^Scenery, c: ^Relief_Camera) -> []raster.Pixel {
	pixels := s.canvas.pixels
	if desk.prefs.aa == 2 {
		delete(s.resolved)
		s.resolved = nil
		return pixels
	}
	if len(s.resolved) != len(pixels) {
		delete(s.resolved)
		s.resolved = make([]raster.Pixel, len(pixels))
	}
	world_rows(s, c, resolve_rows)
	return s.resolved
}

resolve_rows :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	raster.smooth_edges(&s.canvas, s.resolved, first, end, desk.prefs.aa == 1)
}
