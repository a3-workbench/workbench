// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:math"

// Anchor one tuft to each 20 cm cell, independent of camera and tile origin.
grass_cell :: proc(x, y: int) -> ([2]f64, u32) {
	h := u32(x) * 0x9e3779b1 ~ u32(y) * 0x85ebca77
	h = (h ~ (h >> 16)) * 0x7feb352d
	h = h ~ (h >> 15)
	return {0.2 * (f64(x) + f64(h & 255) / 256), 0.2 * (f64(y) + f64((h >> 8) & 255) / 256)},
		h >> 16
}

// Satellite colour is only a proxy for ground cover. Exclude dark shadows,
// neutral paving, roofs, blue water and exposed rock.
grass_tint :: proc(p: ^Patch, pos: [2]f64) -> (raster.Pixel, bool) {
	uv := (pos - p.origin) / p.metres
	img := p.image
	if !(uv.x >= 0 &&
		   uv.y >= 0 &&
		   uv.x < f64(img.width) &&
		   uv.y < f64(img.height)) {return {}, false}
	i := 4 * ((img.height - 1 - int(uv.y)) * img.width + int(uv.x))
	r, g, b := int(img.pixels[i]), int(img.pixels[i + 1]), int(img.pixels[i + 2])
	if g < 35 || g > 184 || r > g + 12 || g < b + 15 || r < b + 5 {return {}, false}
	return {u8(r), u8(g), u8(b), 255}, true
}

grass_root :: proc(heights: []f32, grid: Terrain_Grid, pos: [2]f64) -> (f64, bool) {
	if pos.x < 0 || pos.y < 0 || pos.x >= grid.extent || pos.y >= grid.extent {return 0, false}
	h, _ := relief_sample(heights, pos, grid)
	if h < 0.6 {return 0, false}
	east, _ := relief_sample(heights, pos + [2]f64{1, 0}, grid)
	north, _ := relief_sample(heights, pos + [2]f64{0, 1}, grid)
	dx, dz := east - h, north - h
	return h, dx * dx + dz * dz < 0.35
}

draw_grass :: proc(s: ^Scenery, c: ^Relief_Camera) {
	p := &s.patch
	if underwater_view ||
	   c.radius >= 60 ||
	   !p.loaded ||
	   p.metres <= 0 ||
	   len(p.image.pixels) != 4 * p.image.width * p.image.height ||
	   len(p.image.pixels) == 0 {return}
	heights := active_heights()
	if c.grid.side < 2 || len(heights) != c.grid.side * c.grid.side {return}
	f := &s.canvas
	cx, cy := int(math.floor(c.eye.x * 5)), int(math.floor(c.eye.y * 5))
	// Bound CPU work even on unbroken meadows. Fade height at the far edge.
	for y in cy - 130 ..< cy + 130 {
		for x in cx - 130 ..< cx + 130 {
			pos, seed := grass_cell(x, y)
			delta := pos - c.eye
			if delta.x * delta.x + delta.y * delta.y > 26 * 26 {continue}
			color, green := grass_tint(p, pos)
			if !green {continue}
			h, valid := grass_root(heights, c.grid, pos)
			if !valid {continue}
			q := camera_point(c, {f32(pos.x), f32(h), f32(pos.y)})
			if q.z < 1.25 || q.z > 26 {continue}
			base := raster.project(f, q)
			if base.x < 0 ||
			   base.x >= f32(f.width) ||
			   base.y < 0 ||
			   base.y >= f32(f.height) {continue}
			idx := int(base.y) * f.width + int(base.x)
			if f.ids[idx] != 0 ||
			   f.depth[idx] <= 0 ||
			   abs(1 / f.depth[idx] - q.z) > 0.45 {continue}
			scale := f32(c.focal) * base.z
			fade := clamp((26 - q.z) * 0.125, 0, 1) * clamp(f32(60 - c.radius) * 0.1, 0, 1)
			length := scale * fade * (0.14 + 0.19 * f32(seed & 255) / 255)
			draw_tuft(f, base, color, length, f32(c.cosine), seed)
		}
	}
}

// A tuft is decorative. Preserve terrain depth and entity picking while
// blending narrow blades over the visible ground, before sun occlusion.
draw_tuft :: proc(
	f: ^raster.Frame,
	base: raster.Point,
	tint: raster.Pixel,
	length, cosine: f32,
	seed: u32,
) {
	opacity := 0.6 * clamp((length - 1) / 6, 0, 1)
	if opacity <= 0 {return}
	for j in 0 ..< 5 {
		r := f32((seed >> uint(j * 3)) & 7) / 7
		lean := (f32(j) - 2) * 0.21 + (r - 0.5) * 0.17
		dx := length * lean
		dy := length * (cosine * (0.68 + 0.32 * r) + (1 - cosine) * (r - 0.5) * 0.9)
		steps := min(64, int(max(abs(dx), abs(dy)) + 0.5))
		for k in 0 ..< steps {
			t := (f32(k) + 0.5) / f32(steps)
			x := int(base.x + dx * (0.18 + t))
			y := int(base.y - dy * t)
			if x < 0 || y < 0 || x >= f.width || y >= f.height {break}
			idx := y * f.width + x
			if f.ids[idx] != 0 || f.depth[idx] > base.z * 1.02 {continue}
			p := &f.pixels[idx]
			if p.a == 0 {continue}
			value := 0.68 + 0.54 * t + 0.18 * r
			for ch in 0 ..< 3 {
				blade := f32(tint[ch]) * value
				p[ch] = u8(min(255, (1 - opacity) * f32(p[ch]) + opacity * blade))
			}
		}
	}
}
