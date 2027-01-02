// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import "core:math"

pave_triangle :: proc(
	face: Paving_Face,
	tex, img: paa.Image,
	origin: [2]f64,
	step: f64,
	mask: []u8,
	budget: int,
) -> int {
	a, b, c :=
		(face.points[0] - origin) /
		step,
		(face.points[1] - origin) /
		step,
		(face.points[2] - origin) /
		step
	left := max(0, int(math.floor(min(a.x, b.x, c.x))))
	bottom := max(0, int(math.floor(min(a.y, b.y, c.y))))
	right := min(img.width, int(math.ceil(max(a.x, b.x, c.x))))
	top := min(img.height, int(math.ceil(max(a.y, b.y, c.y))))
	if right <= left || top <= bottom {return 0}
	u, v := b - a, c - a
	det := u.x * v.y - u.y * v.x
	if abs(det) < 1e-7 {return 0}
	cost := (right - left) * (top - bottom)
	if cost > budget {return budget}
	for y in bottom ..< top {
		for x in left ..< right {
			p := [2]f64{f64(x) + 0.5, f64(y) + 0.5} - a
			s := (p.x * v.y - p.y * v.x) / det
			t := (u.x * p.y - u.y * p.x) / det
			if min(s, t, 1 - s - t) < -0.00001 {continue}
			uv := face.uv[0] * f32(1 - s - t) + face.uv[1] * f32(s) + face.uv[2] * f32(t)
			col := clamp(int((uv.x - math.floor(uv.x)) * f32(tex.width)), 0, tex.width - 1)
			row := clamp(int((uv.y - math.floor(uv.y)) * f32(tex.height)), 0, tex.height - 1)
			src := 4 * (col + row * tex.width)
			alpha := int(tex.pixels[src + 3])
			if alpha == 0 {continue}
			dst := (img.height - 1 - y) * img.width + x
			for k in 0 ..< 3 {
				img.pixels[4 * dst + k] = u8(
					(int(img.pixels[4 * dst + k]) * (255 - alpha) +
						int(tex.pixels[src + k]) * alpha +
						127) /
					255,
				)
			}
			img.pixels[4 * dst + 3] = 255
			if len(mask) > dst {mask[dst] = 1}
		}
	}
	return cost
}

pave_airfield :: proc(a: ^Airfield, img: paa.Image, origin: [2]f64, step: f64, mask: []u8) {
	budget := 32 << 20
	for faces, k in a.surfaces {
		for face in faces {
			budget -= pave_triangle(face, a.paint[k], img, origin, step, mask, budget)
			if budget <= 0 {return}
		}
	}
}

// The roadways on aprons have collision geometry only. Restrict the
// correction to neutral paved satellite pixels near these WRP instances.
read_apron :: proc(j: ^GPU_Cover_Stream, p: ^Patch) -> bool {
	a := &j.roads.airfield
	if p.image.width == 0 || p.metres <= 0 || a.paint[2].width == 0 {return false}
	near := false
	for point in a.aprons {
		delta := point - j.center
		if abs(delta.x) < 80 && abs(delta.y) < 80 {near = true; break}
	}
	if !near {return false}
	for y in 0 ..< 96 {
		for x in 0 ..< 96 {
			j.apron[y][x] = false
			pos := (j.center + [2]f64{f64(x) - 47.5, 47.5 - f64(y)} - p.origin) / p.metres
			if min(pos.x, pos.y) < 0 || max(pos.x, pos.y) >= f64(p.image.width) {continue}
			at := 4 * ((p.image.height - 1 - int(pos.y)) * p.image.width + int(pos.x))
			rgb := p.image.pixels[at:][:3]
			j.apron[y][x] =
				rgb[0] >= 68 &&
				rgb[2] >= rgb[0] &&
				max(rgb[0], rgb[1], rgb[2]) - min(rgb[0], rgb[1], rgb[2]) <= 12
		}
	}
	return true
}

paint_apron :: proc(j: ^GPU_Cover_Stream) {
	tex := j.roads.airfield.paint[2]
	n := j.image.width
	for y in 0 ..< n {
		for x in 0 ..< n {
			if !j.apron[y * 96 / n][x * 96 / n] {continue}
			u := (int(j.center.x - 48) * n + 96 * x) % (n * 10)
			v := (int(j.extent - j.center.y - 48) * n + 96 * y) % (n * 10)
			src :=
				4 *
				((u + n * 10) % (n * 10) * tex.width / (n * 10) +
						((v + n * 10) % (n * 10) * tex.height / (n * 10)) * tex.width)
			dst := y * n + x
			copy(j.image.pixels[dst * 4:][:4], tex.pixels[src:][:4])
			j.paved[dst] = 1
		}
	}
}
