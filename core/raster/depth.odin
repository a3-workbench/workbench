// SPDX-License-Identifier: MPL-2.0
package raster

import "core:math"

Clutter_ID :: u32(0x7fff_ffff)
Point :: [3]f32
Pixel :: [4]u8
Frame :: struct {
	width, height: int,
	pixels:        []Pixel,
	depth:         []f32,
	ids:           []u32,
	remaining:     int,
}

destroy :: proc(f: ^Frame) {
	delete(f.pixels)
	delete(f.depth)
	delete(f.ids)
	f^ = {}
}

begin :: proc(f: ^Frame, w, h: int) -> bool {
	if w < 1 || h < 1 || w > 8192 || h > 8192 || w * h > 12_000_000 {return false}
	if f.width != w || f.height != h {
		destroy(f)
		f.width, f.height = w, h
		f.pixels = make([]Pixel, w * h)
		f.depth = make([]f32, w * h)
		f.ids = make([]u32, w * h)
	} else {
		for &p in f.pixels {p = {}}
		for &z in f.depth {z = 0}
		for &i in f.ids {i = 0}
	}
	f.remaining = max(16_000_000, w * h * 12)
	return true
}

// Input coordinates are relative to the viewport. The third component
// is reciprocal camera depth, linear across a projected triangle.
// ID zero reserves the surface for the satellite imagery underneath.
triangle :: proc(f: ^Frame, a, b, c: Point, id: u32, color: Pixel, material: ^Material = nil) {
	u, v := b - a, c - a
	cross := u.x * v.y - u.y * v.x
	if !(abs(cross) > 1e-6) {return}
	left := max(0, int(min(a.x, b.x, c.x) + 0.4999))
	right := min(f.width - 1, int(max(a.x, b.x, c.x) - 0.4999))
	top := max(0, int(min(a.y, b.y, c.y) + 0.4999))
	bottom := min(f.height - 1, int(max(a.y, b.y, c.y) - 0.4999))
	if left > right || top > bottom {return}
	// Stop malicious or degenerate model overdraw without starving terrain.
	if id != 0 {
		f.remaining -= (right - left + 1) * (bottom - top + 1)
		if f.remaining < 0 {return}
	}
	uv0, du, dv: UV
	if material != nil {
		uv0 = material.uv[0] * a.z
		du = material.uv[1] * b.z - uv0
		dv = material.uv[2] * c.z - uv0
	}
	inv := 1 / cross
	ds, dt := v.y * inv, -u.y * inv
	x0 := f32(left) + 0.5 - a.x
	for y in top ..= bottom {
		dy := f32(y) + 0.5 - a.y
		s := (x0 * v.y - dy * v.x) * inv
		t := (dy * u.x - x0 * u.y) * inv
		index := y * f.width + left
		for _ in left ..= right {
			if s >= -0.000001 && t >= -0.000001 && s + t <= 1.000001 {
				z := a.z + s * u.z + t * v.z
				if z > f.depth[index] {
					pixel := color
					if material != nil {pixel = sample(material, (uv0 + du * s + dv * t) / z)}
					if material == nil || pixel.a > 0 {
						f.depth[index] = z
						if id != Clutter_ID {f.ids[index] = id}
						f.pixels[index] = pixel
					}
				}
			}
			index += 1
			s += ds
			t += dt
		}
	}
}

project :: proc(f: ^Frame, p: Point) -> Point {
	inv := 1 / p.z
	return {f32(f.width) * 0.5 + p.x * inv, f32(f.height) * 0.5 + p.y * inv, inv}
}

// Clip the triangle in camera space. Input X and Y already include focal
// length in pixels. Clipping before division also handles a vertex at z=0.
surface :: proc(f: ^Frame, a, b, c: Point, id: u32, color: Pixel, material: ^Material = nil) {
	if a.z < 1 && b.z < 1 && c.z < 1 {return}
	if a.z >= 1 && b.z >= 1 && c.z >= 1 {
		triangle(f, project(f, a), project(f, b), project(f, c), id, color, material)
		return
	}
	prev := c
	n := 0
	polygon: [4]Point
	coords: [4]UV
	for p, i in ([3]Point{a, b, c}) {
		if (p.z >= 1) != (prev.z >= 1) {
			hit := prev + (p - prev) * ((1 - prev.z) / (p.z - prev.z))
			hit.z = 1
			if material != nil {
				before := material.uv[(i + 2) % 3]
				coords[n] = before + (material.uv[i] - before) * ((1 - prev.z) / (p.z - prev.z))
			}
			polygon[n] = project(f, hit)
			n += 1
		}
		if p.z >= 1 {
			if material != nil {coords[n] = material.uv[i]}
			polygon[n] = project(f, p); n += 1
		}
		prev = p
	}
	for j in 2 ..< n {
		if material != nil {
			clipped := material^
			clipped.uv = {coords[0], coords[j - 1], coords[j]}
			triangle(f, polygon[0], polygon[j - 1], polygon[j], id, color, &clipped)
		} else {triangle(f, polygon[0], polygon[j - 1], polygon[j], id, color)}
	}
}

lighting :: proc(u, v: Point, base: Pixel) -> Pixel {
	normal := Point{u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x}
	n2 := normal.x * normal.x + normal.y * normal.y + normal.z * normal.z
	brightness := f32(0.53)
	if n2 > 1e-12 {
		sun := (-0.52 * normal.x + 0.76 * normal.y + 0.39 * normal.z) / math.sqrt(n2)
		brightness += 0.53 * abs(sun)
	}
	color := base
	for &channel in color[:3] {channel = u8(min(255, f32(channel) * brightness))}
	return color
}
