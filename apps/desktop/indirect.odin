// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:math"

// Keep contact darkening local. Opposing depth differences cancel on a plane.
// Ignore foreground silhouettes that are over a metre from the receiver.
contact_shade :: proc(f: ^raster.Frame, x, y: int, d, focal: f32) -> f32 {
	if d > 90 {return 0}
	step := clamp(int(0.13 * focal / max(d, 1)), 1, 7)
	if x < step || y < step || x + step >= f.width || y + step >= f.height {return 0}
	i := y * f.width + x
	amount := f32(0)
	for delta in ([4]int{step, step * f.width, step * (f.width - 1), step * (f.width + 1)}) {
		a, b := f.depth[i - delta], f.depth[i + delta]
		if a <= 0 || b <= 0 {continue}
		h, k := d - 1 / a, d - 1 / b
		if max(abs(h), abs(k)) > 1 {continue}
		amount += clamp((h + k - 0.015) * 6, 0, 1)
	}
	return amount * 0.041 * min(1, (90 - d) / 22)
}

sky_colour :: proc(rise: f32) -> raster.Pixel {
	t := math.sqrt(clamp(rise * 1.7, 0, 1))
	return {u8(211 - 126 * t), u8(222 - 79 * t), u8(226 - 37 * t), 255}
}

// Apply the fallback before sampling real seafloor textures and drawing wrecks.
paint_seabed :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	f := &s.canvas
	for y in first ..< end {
		down := (f64(y) + 0.5 - c.half_h) / c.focal
		step := c.forward * (c.cosine - down * c.sine)
		for x in 0 ..< f.width {
			i := y * f.width + x
			if f.depth[i] <= 0 {continue}
			d := 1 / f64(f.depth[i])
			height := c.altitude - d * (c.sine + down * c.cosine)
			if height >= 0 {continue}
			pos := c.eye + (step + c.right * ((f64(x) + 0.5 - c.half_w) / c.focal)) * d
			f.pixels[i] = seabed_color({f32(pos.x), f32(pos.y)}, f32(-height), f32(d))
		}
	}
}
