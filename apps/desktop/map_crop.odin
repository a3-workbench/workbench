// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import sdl "vendor:sdl3"

// The SDL software backend can scale the entire source before clipping.
// Restrict the blit to visible whole texels, retaining their world alignment.
map_crop :: proc(a: Region, origin: [2]f64, size, scale: f64) -> (sdl.FRect, sdl.FRect, bool) {
	if !(scale > 0 && size > 0) {return {}, {}, false}
	low := [2]f64{f64(a.x), f64(a.y)}
	high := low + [2]f64{f64(a.w), f64(a.h)}
	start, stop: [2]f64
	for i in 0 ..< 2 {
		start[i] = max(0, math.floor((low[i] - origin[i]) / scale))
		stop[i] = min(size, math.ceil((high[i] - origin[i]) / scale))
		if stop[i] <= start[i] {return {}, {}, false}
	}
	extent := stop - start
	offset := origin + start * scale
	src := sdl.FRect{f32(start.x), f32(start.y), f32(extent.x), f32(extent.y)}
	dst := sdl.FRect{f32(offset.x), f32(offset.y), f32(extent.x * scale), f32(extent.y * scale)}
	return src, dst, true
}
