// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import sdl "vendor:sdl3"

// Project each occupied cell once. A compact radial kernel joins clusters
// without adding neighbouring counts to the reported peak.
heat_splat :: proc(field: []f32, w, h: int, cx, cy, radius, weight: f32) {
	left, right := max(0, int(math.ceil(cx - radius))), min(w - 1, int(math.floor(cx + radius)))
	top, bottom := max(0, int(math.ceil(cy - radius))), min(h - 1, int(math.floor(cy + radius)))
	if left > right || top > bottom {return}
	inverse := 1 / (radius * radius)
	for y in top ..= bottom {
		dy := f32(y) - cy
		for x in left ..= right {
			dx := f32(x) - cx
			t := max(f32(0), 1 - (dx * dx + dy * dy) * inverse)
			i := y * w + x
			field[i] = max(field[i], weight * t * t)
		}
	}
}

heat_pixel :: proc(value: f32) -> [4]u8 {
	if value <= 0 {return {}}
	band := clamp(value - 1, 0, 4)
	a, b := heat_colors[int(band)], heat_colors[min(4, int(band) + 1)]
	fraction := band - f32(int(band))
	color: [4]u8
	for shift, i in ([3]uint{16, 8, 0}) {
		start, end := f32((a >> shift) & 255), f32((b >> shift) & 255)
		color[i] = u8(start + (end - start) * fraction)
	}
	color[3] = u8(min(1, value) * (144 + band * 16))
	return color
}

smooth_heat :: proc(
	r: ^sdl.Renderer,
	cells: map[Heat_Key]int,
	a: Region,
	center: [2]f64,
	scale: f64,
	width: int,
) -> bool {
	if min(a.w, a.h) <= 0 {return false}
	step := max(4, (max(a.w, a.h) + 383) / 384)
	w, h := (a.w + step - 1) / step, (a.h + step - 1) / step
	field := make([]f32, w * h, context.temp_allocator)
	side := scale * f64(width)
	radius := max(f32(1.8), f32(side * 1.35 / f64(step)))
	for k, n in cells {
		x := f64(a.w / 2) + ((f64(k.east) + 0.5) * f64(width) - center.x) * scale
		y := f64(a.h / 2) + (center.y - (f64(k.north) + 0.5) * f64(width)) * scale
		heat_splat(
			field,
			w,
			h,
			f32(x / f64(step)) - 0.5,
			f32(y / f64(step)) - 0.5,
			radius,
			f32(heat_band(n) + 1),
		)
	}
	pixels := make([][4]u8, len(field), context.temp_allocator)
	for val, i in field {pixels[i] = heat_pixel(val)}
	t := &desk.heat.texture
	if t^ != nil && (t^.w != i32(w) || t^.h != i32(h)) {sdl.DestroyTexture(t^); t^ = nil}
	if t^ == nil {
		t^ = sdl.CreateTexture(r, .RGBA32, .STREAMING, i32(w), i32(h))
		if t^ == nil {return false}
		sdl.SetTextureScaleMode(t^, .LINEAR)
		sdl.SetTextureBlendMode(t^, sdl.BLENDMODE_BLEND)
	}
	if !sdl.UpdateTexture(t^, nil, raw_data(pixels), i32(w * 4)) {return false}
	dst := sdl.FRect{f32(a.x), f32(a.y), f32(w * step), f32(h * step)}
	return sdl.RenderTexture(r, t^, nil, &dst)
}
