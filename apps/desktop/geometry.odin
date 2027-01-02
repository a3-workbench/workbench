// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/raster"
import "core:math"

Placement :: [4][3]f32
Projected :: struct {
	local, camera, screen: raster.Point,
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
		camera := camera_point(c, local + pose[3])
		scratch[i] = {
			local  = local,
			camera = camera,
		}
		if camera.z >= 1 {scratch[i].screen = raster.project(f, camera)}
	}
	for face, i in m.faces {
		if f.remaining < 0 {return}
		a, b, d := scratch[face[0]], scratch[face[1]], scratch[face[2]]
		inside := a.camera.z >= 1 && b.camera.z >= 1 && d.camera.z >= 1
		if inside && !covers_pixel(a.screen, b.screen, d.screen, f.width, f.height) {continue}
		color := raster.lighting(b.local - a.local, d.local - a.local, base)
		mat: raster.Material
		ptr: ^raster.Material
		if shape != nil && i < len(shape.materials.faces) {
			idx := shape.materials.faces[i]
			if idx >= 0 && idx < len(shape.textures) && shape.textures[idx].width > 0 {
				uv := shape.materials.uv
				light := f32(color.r) / f32(base.r) * 1.32
				if shape.cutouts[idx] && base.g > base.r {light = canopy_light(light)}
				mat = {
					image      = shape.textures[idx],
					uv         = {uv[face[0]], uv[face[1]], uv[face[2]]},
					brightness = light,
					linear     = desk.prefs.sampling == 0,
				}
				ptr = &mat
			}
		}
		if inside {
			raster.triangle(f, a.screen, b.screen, d.screen, id, color, ptr)
		} else {
			raster.surface(f, a.camera, b.camera, d.camera, id, color, ptr)
		}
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

// Reject subpixel faces whose bounds contain no pixel centre before
// computing normals or preparing texture coordinates.
covers_pixel :: #force_inline proc(a, b, c: raster.Point, w, h: int) -> bool {
	left := max(0, int(min(a.x, b.x, c.x) + 0.4999))
	right := min(w - 1, int(max(a.x, b.x, c.x) - 0.4999))
	if left > right {return false}
	top := max(0, int(min(a.y, b.y, c.y) + 0.4999))
	bottom := min(h - 1, int(max(a.y, b.y, c.y) - 0.4999))
	return top <= bottom
}
