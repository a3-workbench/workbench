// SPDX-License-Identifier: MPL-2.0
package mesh

import "core:math"

Camera :: struct {
	yaw, pitch, zoom: f32,
	edges:            bool,
}

Pixel :: [4]u8
Canvas :: struct {
	width, height: int,
	pixels:        []Pixel,
	depth:         []f32,
	budget:        int,
}

render :: proc(m: Mesh, camera: Camera, width, height: int, pixels: []Pixel) -> bool {
	if width < 1 ||
	   height < 1 ||
	   width > 4096 ||
	   height > 4096 ||
	   len(pixels) != width * height {return false}
	depth := make([]f32, len(pixels))
	defer delete(depth)
	canvas := Canvas{width, height, pixels, depth, 32000000}
	for &z in depth {z = -1e30}
	for &p in pixels {p = {26, 30, 35, 255}}
	rotated := make([]Point, len(m.vertices))
	defer delete(rotated)
	sy, cy := math.sin(camera.yaw), math.cos(camera.yaw)
	sp, cp := math.sin(camera.pitch), math.cos(camera.pitch)
	scale := f32(min(width, height)) * 0.67 * camera.zoom
	for v, i in m.vertices {
		x, z := cy * v.x + sy * v.z, cy * v.z - sy * v.x
		rotated[i] = {
			x * scale + f32(width) * 0.5,
			(sp * z - cp * v.y) * scale + f32(height) * 0.5,
			(cp * z + sp * v.y) * scale,
		}
	}
	for f in m.faces {
		triangle(&canvas, rotated[f[0]], rotated[f[1]], rotated[f[2]], camera.edges)
		if canvas.budget < 0 {return false}
	}
	return true
}

// Orthographic, double-sided flat shading. Interpolate the camera depth
// at pixel centres, so surface visibility does not depend on OBJ face order.
triangle :: proc(c: ^Canvas, a, b, d: Point, edges: bool) {
	u, v := b - a, d - a
	n := Point{u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x}
	if abs(n.z) < 0.00001 {return}
	x0 := max(0, int(min(a.x, b.x, d.x)))
	x1 := min(c.width - 1, int(max(a.x, b.x, d.x)))
	y0 := max(0, int(min(a.y, b.y, d.y)))
	y1 := min(c.height - 1, int(max(a.y, b.y, d.y)))
	if x0 > x1 || y0 > y1 {return}
	c.budget -= (x1 - x0 + 1) * (y1 - y0 + 1)
	if c.budget < 0 {return}
	light :=
		abs(-0.37 * n.x - 0.74 * n.y - 0.56 * n.z) / math.sqrt(n.x * n.x + n.y * n.y + n.z * n.z)
	color := Pixel{u8(68 + 140 * light), u8(83 + 142 * light), u8(99 + 140 * light), 255}
	inv := 1 / n.z
	// Convert a fixed half-stroke in pixels to each edge's barycentric units.
	line: Point
	if edges {
		for side, i in ([3]Point{v, u, u - v}) {
			line[i] = min(0.22, 0.72 * abs(inv) * math.sqrt(side.x * side.x + side.y * side.y))
		}
	}
	for y in y0 ..= y1 {
		py := f32(y) + 0.5 - a.y
		for x in x0 ..= x1 {
			px := f32(x) + 0.5 - a.x
			s, t := (px * v.y - py * v.x) * inv, (py * u.x - px * u.y) * inv
			if s < 0 || t < 0 || s + t > 1 {continue}
			idx := y * c.width + x
			z := a.z + s * u.z + t * v.z
			if z <= c.depth[idx] {continue}
			c.depth[idx] = z
			wire := edges && (s < line.x || t < line.y || 1 - s - t < line.z)
			c.pixels[idx] = Pixel{59, 189, 169, 255} if wire else color
		}
	}
}
