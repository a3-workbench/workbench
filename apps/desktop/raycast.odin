// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"

// Parameter t is camera depth in metres. Rays are not normalized, so the
// renderer's near plane is always t = Relief_Near.
Terrain_Ray :: struct {
	origin, step: [2]f64,
	height, rise: f64,
}

Ray_Cell :: Relief_Size / Relief_Cells

// Intersect the horizontal map bounds and the vertical range accepted by
// the terrain reader. Retain upward rays that could hit a distant ridge.
ray_interval :: proc(ray: Terrain_Ray, grid := altis_grid) -> (first, last: f64, ok: bool) {
	first, last = Relief_Near, 1e20
	start := [3]f64{ray.origin.x, ray.origin.y, ray.height}
	speed := [3]f64{ray.step.x, ray.step.y, ray.rise}
	extent := [3]f64{grid.extent, grid.extent, 9000}
	for rate, i in speed {
		low := view_floor() if i == 2 else 0
		if abs(rate) < 1e-14 {
			if start[i] < low || start[i] > extent[i] {return 0, 0, false}
			continue
		}
		t0, t1 := (low - start[i]) / rate, (extent[i] - start[i]) / rate
		first = max(first, min(t0, t1))
		last = min(last, max(t0, t1))
	}
	return first, last, first <= last
}

// A bilinear patch along a straight ray is quadratic. Solve both roots,
// including a tangency where the signs at the endpoints are identical.
// Parameters are local to the current cell interval, from zero to one.
ray_first_root :: proc(a, b, c: f64) -> (f64, bool) {
	epsilon :: 1e-10
	if abs(c) < epsilon {return 0, true}
	if abs(a) < epsilon {
		if abs(b) < epsilon {return 0, false}
		root := -c / b
		return clamp(root, 0, 1), root >= -epsilon && root <= 1 + epsilon
	}
	d := b * b - 4 * a * c
	if d < -1e-13 * (b * b + abs(4 * a * c)) {return 0, false}
	// Choose the sign that avoids cancellation, then use the product of roots.
	s := math.sqrt(max(0.0, d))
	q := -0.5 * (b + (s if b >= 0 else -s))
	if q == 0 {return 0, false}
	lo, hi := q / a, c / q
	if hi < lo {lo, hi = hi, lo}
	if lo >= -epsilon && lo <= 1 + epsilon {return clamp(lo, 0, 1), true}
	if hi >= -epsilon && hi <= 1 + epsilon {return clamp(hi, 0, 1), true}
	return 0, false
}

ray_patch :: proc(
	heights: []f32,
	ray: Terrain_Ray,
	cell: [2]int,
	t0, t1: f64,
	grid := altis_grid,
) -> (
	f64,
	bool,
) {
	// Repeat the last row/column across the narrow strip at the world edges.
	x, y := cell.x, cell.y
	next_x, next_y := min(x + 1, grid.side - 1), min(y + 1, grid.side - 1)
	z00 := f64(heights[y * grid.side + x])
	z10 := f64(heights[y * grid.side + next_x])
	z01 := f64(heights[next_y * grid.side + x])
	z11 := f64(heights[next_y * grid.side + next_x])
	p := (ray.origin + ray.step * t0) / grid.step - [2]f64{f64(x), f64(y)}
	v := ray.step * ((t1 - t0) / grid.step)
	dx, dy, twist := z10 - z00, z01 - z00, z00 - z10 - z01 + z11
	h := z00 + dx * p.x + dy * p.y + twist * p.x * p.y
	start := ray.height + ray.rise * t0
	end := ray.height + ray.rise * t1
	a := -twist * v.x * v.y
	b := ray.rise * (t1 - t0) - dx * v.x - dy * v.y - twist * (p.x * v.y + p.y * v.x)
	u, found := ray_first_root(a, b, start - h)
	if found {return t0 + (t1 - t0) * u, true}
	if underwater_view {return 0, false}
	// The ray is clipped to heights >= 0. Its only intersection with a
	// flooded patch can be at a sea-level endpoint of that interval.
	if abs(start) < 1e-9 && h <= 0 {return t0, true}
	if abs(end) < 1e-9 && a + b + start - h >= 0 {return t1, true}
	return 0, false
}

// Visit cells front to back. A corner crossing advances both axes together.
trace_terrain :: proc(heights: []f32, ray: Terrain_Ray) -> (point: [3]f64, ok: bool) {
	grid := grid_for(heights)
	if len(heights) != grid.side * grid.side {return {}, false}
	first, last, inside := ray_interval(ray, grid)
	if !inside {return {}, false}
	entry := (ray.origin + ray.step * first) / grid.step
	cell, step: [2]int
	next, spacing: [2]f64
	for rate, i in ray.step {
		cell[i] = clamp(int(entry[i]), 0, grid.side - 1)
		if abs(rate) < 1e-14 {
			next[i] = 1e30
			continue
		}
		step[i] = 1 if rate > 0 else -1
		boundary := cell[i] + 1 if rate > 0 else cell[i]
		next[i] = max(first, (f64(boundary) * grid.step - ray.origin[i]) / rate)
		spacing[i] = grid.step / abs(rate)
	}
	for cell.x >= 0 && cell.y >= 0 && cell.x < grid.side && cell.y < grid.side {
		stop := min(last, next.x, next.y)
		if depth, hit := ray_patch(heights, ray, cell, first, stop, grid); hit {
			p := ray.origin + depth * ray.step
			p.x = clamp(p.x, 0, grid.extent)
			p.y = clamp(p.y, 0, grid.extent)
			height, _ := relief_sample(heights, p, grid)
			return {p.x, height, p.y}, true
		}
		if stop >= last {break}
		for axis in 0 ..< 2 {
			if next[axis] <= stop {
				cell[axis] += step[axis]
				next[axis] += spacing[axis]
			}
		}
		first = stop
	}
	return {}, false
}

terrain_hit :: proc(
	a: Region,
	heights: []f32,
	cam: Orbit,
	x, y: int,
) -> (
	point: [3]f64,
	ok: bool,
) {
	if x < a.x || x >= a.x + a.w || y < a.y || y >= a.y + a.h {return {}, false}
	c, valid := relief_camera(a, heights, cam.center, cam.distance, cam.yaw, cam.pitch)
	if !valid {return {}, false}
	right := (f64(x) - c.mid_x) / c.focal
	down := (f64(y) - c.mid_y) / c.focal
	ray := Terrain_Ray {
		origin = c.eye,
		height = c.altitude,
		step   = c.right * right + c.forward * (c.cosine - down * c.sine),
		rise   = -(c.sine + down * c.cosine),
	}
	return trace_terrain(heights, ray)
}
