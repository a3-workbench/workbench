// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"

gpu_dot :: #force_inline proc(a, b: [3]f32) -> f32 {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

gpu_cross :: #force_inline proc(a, b: [3]f32) -> [3]f32 {
	return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}
}

// Transform a ray once per instance. The inverse basis accounts for
// scaled and banked world placements without transforming every vertex.
gpu_local_ray :: proc(p: Placement, offset, ray: [3]f32) -> (origin, dir: [3]f32, ok: bool) {
	rows := [3][3]f32{gpu_cross(p[1], p[2]), gpu_cross(p[2], p[0]), gpu_cross(p[0], p[1])}
	det := gpu_dot(p[0], rows[0])
	if !(abs(det) > 1e-10) {return}
	for row, i in rows {
		origin[i] = gpu_dot(offset, row) / det
		dir[i] = gpu_dot(ray, row) / det
	}
	ok = true
	return
}

// Test the local box before visiting faces. Tall buildings and thin
// fences cover only a fraction of their enclosing sphere.
gpu_ray_box :: proc(g: ^GPU_Mesh, origin, dir: [3]f32, limit: f32) -> bool {
	first, last := f32(Relief_Near), limit
	for rate, i in dir {
		if abs(rate) < 1e-12 {
			if origin[i] < g.low[i] || origin[i] > g.high[i] {return false}
			continue
		}
		a, b := (g.low[i] - origin[i]) / rate, (g.high[i] - origin[i]) / rate
		first = max(first, min(a, b))
		last = min(last, max(a, b))
		if first > last {return false}
	}
	return true
}

gpu_intersection :: proc(
	shape: ^Shape,
	origin, dir: [3]f32,
	limit: f32,
	clip: [3]f32 = {},
) -> f32 {
	m := &shape.geometry
	nearest := limit
	for face, i in m.faces {
		a := m.vertices[face[0]]
		e1, e2 := m.vertices[face[1]] - a, m.vertices[face[2]] - a
		p := gpu_cross(dir, e2)
		det := gpu_dot(e1, p)
		if abs(det) < 1e-10 {continue}
		d := origin - a
		u := gpu_dot(d, p) / det
		if u < 0 || u > 1 {continue}
		q := gpu_cross(d, e1)
		v := gpu_dot(dir, q) / det
		if v < 0 || u + v > 1 {continue}
		depth := gpu_dot(e2, q) / det
		if !(depth >= Relief_Near && depth < nearest) {continue}
		if clip.x + depth * clip.y > clip.z {continue}
		idx := gpu_material(shape, i) - 1
		if idx >= 0 && shape.cutouts[idx] {
			mat := raster.Material {
				image  = shape.textures[idx],
				linear = desk.prefs.sampling == 0,
			}
			uv := shape.materials.uv
			coord := uv[face[0]] * (1 - u - v) + uv[face[1]] * u + uv[face[2]] * v
			if raster.sample(&mat, coord).a == 0 {continue}
		}
		nearest = depth
	}
	return nearest
}

// Test visible instances only. Clamping the nearest point to the visible
// ray segment also rejects geometry behind the terrain or a closer hit.
gpu_pick_objects :: proc(b: ^GPU_Batch, eye, ray: [3]f32, limit: f32) -> (u32, f32) {
	id: u32
	nearest := limit
	inv := 1 / gpu_dot(ray, ray)
	for shape in b.previous {
		g := shape.gpu_mesh
		if g == nil {continue}
		items := g.textured[:] if len(g.textured) > 0 else g.tinted[:]
		for &item, i in items {
			pose := item.pose
			d := eye - pose[3]
			t := clamp(-gpu_dot(d, ray) * inv, Relief_Near, nearest)
			delta := d + ray * t
			scale2 :=
				gpu_dot(pose[0], pose[0]) + gpu_dot(pose[1], pose[1]) + gpu_dot(pose[2], pose[2])
			if gpu_dot(delta, delta) > shape.radius * shape.radius * scale2 {continue}
			org, dir, ok := gpu_local_ray(pose, d, ray)
			if !ok || !gpu_ray_box(g, org, dir, nearest) {continue}
			clip: [3]f32
			if b.section != 0 && g.ids[i] == b.section {clip = {eye.y, ray.y, b.ceiling}}
			depth := gpu_intersection(shape, org, dir, nearest, clip)
			if depth < nearest {nearest = depth; id = g.ids[i]}
		}
	}
	if id == 0 {return 0, 0}
	return id, 1 / nearest
}

// A stationary pointer may request the same hit on every UI redraw.
// Invalidate even a cached miss when the scene regenerates.
GPU_Hit :: struct {
	valid: bool,
	x, y:  int,
	id:    u32,
	depth: f32,
}

gpu_pick :: proc(s: ^Scenery, c: ^Relief_Camera, x, y: int) -> (u32, f32) {
	if x < 0 || y < 0 || x >= s.canvas.width || y >= s.canvas.height || c.focal <= 0 {return 0, 0}
	pick := &s.gpu_batch.pick
	if pick.valid && pick.x == x && pick.y == y {return pick.id, pick.depth}
	pick^ = {
		valid = true,
		x     = x,
		y     = y,
	}
	right := (f64(x) + 0.5 - c.half_w) / c.focal
	down := (f64(y) + 0.5 - c.half_h) / c.focal
	step := c.right * right + c.forward * (c.cosine - down * c.sine)
	rise := -(c.sine + down * c.cosine)
	limit := f32(1e20)
	if p, hit := trace_terrain(active_heights(), Terrain_Ray{c.eye, step, c.altitude, rise}); hit {
		limit = camera_point(c, {f32(p.x), f32(p.y), f32(p.z)}).z
		if limit <= Relief_Near {return 0, 0}
	}
	eye := [3]f32{f32(c.eye.x), f32(c.altitude), f32(c.eye.y)}
	pick.id, pick.depth = gpu_pick_objects(
		&s.gpu_batch,
		eye,
		{f32(step.x), f32(rise), f32(step.y)},
		limit,
	)
	return pick.id, pick.depth
}
