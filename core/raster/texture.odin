// SPDX-License-Identifier: MPL-2.0
package raster

import "../paa"
import "core:math"

UV :: [2]f32
Material :: struct {
	image:      paa.Image,
	uv:         [3]UV,
	brightness: f32,
	linear:     bool,
}

sample :: proc(texture: ^Material, coord: UV) -> Pixel {
	img := texture.image
	u, v := coord.x - math.floor(coord.x), coord.y - math.floor(coord.y)
	if texture.linear {return filtered(texture, u, v)}
	x := clamp(int(u * f32(img.width)), 0, img.width - 1)
	y := clamp(int(v * f32(img.height)), 0, img.height - 1)
	at := 4 * (y * img.width + x)
	if img.pixels[at + 3] < 100 {return {}}
	light := texture.brightness
	return {
		u8(min(255, f32(img.pixels[at]) * light)),
		u8(min(255, f32(img.pixels[at + 1]) * light)),
		u8(min(255, f32(img.pixels[at + 2]) * light)),
		255,
	}
}

// Reproject the terrain depth buffer into the local satellite patch. Keep
// untouched pixels transparent where the low-resolution map is still needed.
paint_ground :: proc(
	f: ^Frame,
	img: paa.Image,
	origin, eye, forward, right: UV,
	focal, sine, cosine: f32,
	first := 0,
	end := -1,
	metres: f32 = 1,
) {
	if !(metres > 0) ||
	   img.width < 2 ||
	   img.height < 2 ||
	   len(img.pixels) != 4 * img.width * img.height {return}
	limit := f.height if end < 0 else min(end, f.height)
	for y in max(0, first) ..< limit {
		down := (f32(y) + 0.5 - f32(f.height) * 0.5) / focal
		base := forward * (cosine - down * sine)
		for x in 0 ..< f.width {
			idx := y * f.width + x
			if f.depth[idx] <= 0 {continue}
			horizontal := (f32(x) + 0.5 - f32(f.width) * 0.5) / focal
			coord := (eye - origin + (base + right * horizontal) / f.depth[idx]) / metres
			u, v := coord.x - 0.5, f32(img.height) - coord.y - 0.5
			if u < 0 || v < 0 || u >= f32(img.width - 1) || v >= f32(img.height - 1) {continue}
			offset := 4 * (int(v) * img.width + int(u))
			next := offset + 4 * img.width
			s, t := u - f32(int(u)), v - f32(int(v))
			for ch in 0 ..< 3 {
				i, j := offset + ch, next + ch
				top := f32(img.pixels[i]) * (1 - s) + f32(img.pixels[i + 4]) * s
				bottom := f32(img.pixels[j]) * (1 - s) + f32(img.pixels[j + 4]) * s
				f.pixels[idx][ch] = u8(top * (1 - t) + bottom * t)
			}
			edge := min(u, v, f32(img.width) - u, f32(img.height) - v)
			f.pixels[idx].a = u8(min(255, edge * 3))
		}
	}
}

// Texel centres are offset by half a pixel. Repeat both neighbours at
// seams so a tiled wall has no artificial border.
filtered :: proc(texture: ^Material, u, v: f32) -> Pixel {
	img := texture.image
	x, y := u * f32(img.width) - 0.5, v * f32(img.height) - 0.5
	l, t := int(math.floor(x)), int(math.floor(y))
	dx, dy := x - f32(l), y - f32(t)
	if l < 0 {l = img.width - 1}
	if t < 0 {t = img.height - 1}
	r := 0 if l + 1 >= img.width else l + 1
	b := 0 if t + 1 >= img.height else t + 1
	lt, rt := 4 * (t * img.width + l), 4 * (t * img.width + r)
	lb, rb := 4 * (b * img.width + l), 4 * (b * img.width + r)
	p := img.pixels
	out: Pixel
	for i := 3; i >= 0; i -= 1 {
		top := f32(p[lt + i]) * (1 - dx) + f32(p[rt + i]) * dx
		bottom := f32(p[lb + i]) * (1 - dx) + f32(p[rb + i]) * dx
		value := top * (1 - dy) + bottom * dy
		if i == 3 {
			if value < 100 {return {}}
			out.a = 255
		} else {out[i] = u8(min(255, value * texture.brightness))}
	}
	return out
}
