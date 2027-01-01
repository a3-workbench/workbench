// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/raster"
import "core:math"

Placement :: [4][3]f32
Projected :: struct {
	local, camera: raster.Point,
}

camera_point :: proc(c: ^Relief_Camera, p: raster.Point) -> raster.Point {
	east, north := f64(p.x) - c.eye.x, f64(p.z) - c.eye.y
	q := east * c.forward.x + north * c.forward.y
	side := east * c.right.x + north * c.right.y
	down := c.altitude - f64(p.y)
	return {
		f32(side * c.focal),
		f32((down * c.cosine - q * c.sine) * c.focal),
		f32(q * c.cosine + down * c.sine),
	}
}

// Matrices in the world file store right, up, forward, position in that order.
draw_geometry :: proc(
	f: ^raster.Frame,
	c: ^Relief_Camera,
	m: ^mesh.Mesh,
	pose: Placement,
	scratch: []Projected,
	id: u32,
	base: raster.Pixel,
	shape: ^Shape = nil,
) {
	if len(scratch) < len(m.vertices) {return}
	for p, i in m.vertices {
		local := pose[0] * p.x + pose[1] * p.y + pose[2] * p.z
		scratch[i] = {local, camera_point(c, local + pose[3])}
	}
	for face, i in m.faces {
		if f.remaining < 0 {return}
		a, b, d := scratch[face[0]], scratch[face[1]], scratch[face[2]]
		color := raster.lighting(b.local - a.local, d.local - a.local, base)
		if shape != nil && i < len(shape.materials.faces) {
			idx := shape.materials.faces[i]
			if idx >= 0 && idx < len(shape.textures) && shape.textures[idx].width > 0 {
				uv := shape.materials.uv
				mat := raster.Material {
					image      = shape.textures[idx],
					uv         = {uv[face[0]], uv[face[1]], uv[face[2]]},
					brightness = f32(color.r) / f32(base.r) * 1.32,
					linear     = desk.prefs.sampling == 0,
				}
				raster.surface(f, a.camera, b.camera, d.camera, id, color, &mat)
				continue
			}
		}
		raster.surface(f, a.camera, b.camera, d.camera, id, color)
	}
}

visible_sphere :: proc(c: ^Relief_Camera, p: raster.Point, radius: f32) -> bool {
	q := camera_point(c, p)
	if q.z + radius < 1 {return false}
	x := f32(c.half_w)
	y := f32(c.half_h)
	f := f32(c.focal)
	return(
		abs(q.x) <= q.z * x + radius * math.sqrt(f * f + x * x) &&
		abs(q.y) <= q.z * y + radius * math.sqrt(f * f + y * y) \
	)
}
