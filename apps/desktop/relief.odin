// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:math"
import sdl "vendor:sdl3"

Relief_Size :: 30720.0
Relief_Cells :: 4096
Relief_Near :: 1.0

Terrain_Grid :: struct {
	side:         int,
	extent, step: f64,
}
altis_grid :: Terrain_Grid{Relief_Cells, Relief_Size, 7.5}

Relief_Camera :: struct {
	grid:                                  Terrain_Grid,
	frame:                                 ^raster.Frame,
	eye, forward, right:                   [2]f64,
	altitude, sine, cosine, focal, radius: f64,
	half_w, half_h, mid_x, mid_y:          f64,
}

// Bilinear heights and analytic derivatives share the same four samples.
// Surface mode flattens submerged samples after interpolation.
relief_sample :: proc(heights: []f32, p: [2]f64, grid := altis_grid) -> (h, light: f64) {
	z, east, slope := relief_gradient(heights, p, grid)
	if z <= 0 && !underwater_view {return 0, 1}
	// Northwest sunlight, with enough ambient light for dark satellite pixels.
	diffuse := (0.72 + 0.55 * east - 0.42 * slope) / math.sqrt(1 + east * east + slope * slope)
	return z, clamp(0.48 + 0.63 * diffuse, 0.46, 1)
}

relief_gradient :: proc(heights: []f32, p: [2]f64, grid: Terrain_Grid) -> (f64, f64, f64) {
	u := clamp(p.x / grid.step, 0, f64(grid.side - 1))
	v := clamp(p.y / grid.step, 0, f64(grid.side - 1))
	x, y := min(int(u), grid.side - 2), min(int(v), grid.side - 2)
	sx, sy := u - f64(x), v - f64(y)
	i := y * grid.side + x
	a, b := f64(heights[i]), f64(heights[i + 1])
	c, d := f64(heights[i + grid.side]), f64(heights[i + grid.side + 1])
	south, north := a + sx * (b - a), c + sx * (d - c)
	z := south + sy * (north - south)
	if z <= 0 && !underwater_view {return 0, 0, 0}
	east := ((b - a) + sy * ((d - c) - (b - a))) / grid.step
	slope := (north - south) / grid.step
	return z, east, slope
}

relief_camera :: proc(
	a: Region,
	heights: []f32,
	center: [2]f64,
	distance, yaw, pitch: f64,
) -> (
	Relief_Camera,
	bool,
) {
	grid := grid_for(heights)
	if a.w <= 0 || a.h <= 0 || len(heights) != grid.side * grid.side {return {}, false}
	if !(abs(center.x) <= 1e9 &&
		   abs(center.y) <= 1e9 &&
		   distance > 0 &&
		   distance < 1e9 &&
		   abs(yaw) <= 1e10 &&
		   abs(pitch) <= 10) {return {}, false}
	target := [2]f64{clamp(center.x, 0, grid.extent), clamp(center.y, 0, grid.extent)}
	radius := clamp(distance, 4, 65000)
	angle := clamp(pitch, 0.06, math.PI / 2)
	reach := radius * math.cos(angle)
	c: Relief_Camera
	c.grid = grid
	c.forward = {math.sin(yaw), math.cos(yaw)}
	c.right = {c.forward.y, -c.forward.x}
	c.eye = target - reach * c.forward
	ground_h, _ := relief_sample(heights, target, grid)
	eye_h, _ := relief_sample(heights, c.eye, grid)
	clearance := clamp(radius * 0.2, 1.65, 5)
	c.altitude = max(eye_h + clearance, ground_h + radius * math.sin(angle))
	rise := c.altitude - ground_h
	c.radius = math.sqrt(reach * reach + rise * rise)
	c.sine, c.cosine = rise / c.radius, reach / c.radius
	c.half_w, c.half_h = f64(a.w) * 0.5, f64(a.h) * 0.5
	c.mid_x, c.mid_y = f64(a.x) + c.half_w, f64(a.y) + c.half_h
	c.focal = max(c.half_h * 1.9, c.half_w * 0.85)
	return c, true
}

relief_project :: proc(
	a: Region,
	heights: []f32,
	center: [2]f64,
	distance, yaw, pitch: f64,
	point: [2]f64,
) -> (
	x, y: int,
	visible: bool,
) {
	grid := grid_for(heights)
	if !(point.x >= 0 &&
		   point.x <= grid.extent &&
		   point.y >= 0 &&
		   point.y <= grid.extent) {return 0, 0, false}
	c, ok := relief_camera(a, heights, center, distance, yaw, pitch)
	if !ok {return 0, 0, false}
	delta := point - c.eye
	side := delta.x * c.right.x + delta.y * c.right.y
	forward := delta.x * c.forward.x + delta.y * c.forward.y
	p := relief_node(&c, heights, point, side, forward)
	if p[2] < Relief_Near {return 0, 0, false}
	px, py := p[0] / p[2], p[1] / p[2]
	if px < -c.half_w || px >= c.half_w || py < -c.half_h || py >= c.half_h {return 0, 0, false}
	return int(c.mid_x + px), int(c.mid_y + py), true
}

// Camera coordinates (x*f, y*f, depth), satellite UV and light. Clip before
// division so vertices that cross the eye plane cannot produce giant triangles.
Relief_Node :: [6]f64

relief_node :: proc(c: ^Relief_Camera, heights: []f32, p: [2]f64, side, q: f64) -> Relief_Node {
	h, light := relief_sample(heights, p, c.grid)
	down := c.altitude - h
	return {
		side * c.focal,
		(down * c.cosine - q * c.sine) * c.focal,
		q * c.cosine + down * c.sine,
		p.x / c.grid.extent,
		1 - p.y / c.grid.extent,
		light,
	}
}

relief_vertex :: proc(c: ^Relief_Camera, p: Relief_Node) -> sdl.Vertex {
	light := f32(p[5])
	return sdl.Vertex {
		position = {f32(c.mid_x + p[0] / p[2]), f32(c.mid_y + p[1] / p[2])},
		color = {light, light, light, 1},
		tex_coord = {f32(clamp(p[3], 0, 1)), f32(clamp(p[4], 0, 1))},
	}
}

relief_plane :: proc(c: ^Relief_Camera, p: Relief_Node, i: int) -> f64 {
	switch i {
	case 0:
		return p[2] - Relief_Near
	case 1:
		return c.half_w * p[2] + p[0]
	case 2:
		return c.half_w * p[2] - p[0]
	case 3:
		return c.half_h * p[2] + p[1]
	case 4:
		return c.half_h * p[2] - p[1]
	case 5:
		return p[3]
	case 6:
		return 1 - p[3]
	case 7:
		return p[4]
	}
	return 1 - p[4]
}

relief_outside :: proc(c: ^Relief_Camera, p: Relief_Node) -> u16 {
	mask: u16
	for plane in 0 ..< 9 {
		if relief_plane(c, p, plane) < 0 {mask |= 1 << uint(plane)}
	}
	return mask
}

Relief_Corner :: struct {
	node:   Relief_Node,
	mask:   u16,
	vertex: sdl.Vertex,
}

relief_triangle :: proc(c: ^Relief_Camera, out: ^[dynamic]sdl.Vertex, a, b, d: ^Relief_Corner) {
	if a.mask & b.mask & d.mask != 0 {return}
	mask := a.mask | b.mask | d.mask
	if mask == 0 {
		if c.frame != nil {terrain_depth(c.frame, a.node, b.node, d.node)}
		append(out, a.vertex, b.vertex, d.vertex)
		return
	}
	// Each half-space adds at most one vertex to the clipped convex polygon.
	work: [2][12]Relief_Node
	polygon, next := &work[0], &work[1]
	polygon[0], polygon[1], polygon[2] = a.node, b.node, d.node
	count := 3
	for plane in 0 ..< 9 {
		if mask & (1 << uint(plane)) == 0 {continue}
		prev := polygon[count - 1]
		before := relief_plane(c, prev, plane)
		n := 0
		for point in polygon[:count] {
			after := relief_plane(c, point, plane)
			if (before >= 0) != (after >= 0) {
				next[n] = prev + (point - prev) * (before / (before - after))
				n += 1
			}
			if after >= 0 {
				next[n] = point
				n += 1
			}
			prev, before = point, after
		}
		if n < 3 {return}
		polygon, next = next, polygon
		count = n
	}
	root := relief_vertex(c, polygon[0])
	for j in 2 ..< count {
		if c.frame != nil {terrain_depth(c.frame, polygon[0], polygon[j - 1], polygon[j])}
		append(out, root, relief_vertex(c, polygon[j - 1]), relief_vertex(c, polygon[j]))
	}
}

relief_row :: proc(c: ^Relief_Camera, heights: []f32, q: f64, corners: []Relief_Corner) {
	// Use the deepest visible plane to bound the horizontal field.
	half_width := max(
		0.0,
		(q * c.cosine + (c.altitude - view_floor()) * c.sine) * c.half_w / c.focal,
	)
	// Near a summit the projected sea-level footprint can dwarf the visible
	// hillside. Concentrate columns around the focus without losing the edges.
	focus := min(1.0, max(abs(q), c.radius) / max(1.0, half_width))
	middle := c.eye + q * c.forward
	for &corner, i in corners {
		t := 2 * f64(i) / f64(len(corners) - 1) - 1
		// The conservative ocean floor can be kilometres beneath the
		// camera. Keep the inner columns close to the actual focus.
		spread := t * t
		if underwater_view {spread *= spread; spread *= spread}
		side := half_width * t * (focus + (1 - focus) * spread)
		point := middle + side * c.right
		corner.node = relief_node(c, heights, point, side, q)
		corner.mask = relief_outside(c, corner.node)
		if corner.mask == 0 {corner.vertex = relief_vertex(c, corner.node)}
	}
}

relief_submit :: proc(r: ^sdl.Renderer, tex: ^sdl.Texture, out: ^[dynamic]sdl.Vertex) -> bool {
	if len(out^) == 0 {return true}
	ok := sdl.RenderGeometry(r, tex, raw_data(out^[:]), i32(len(out^)), nil, 0)
	clear(out)
	return ok
}

// A horizontal camera ray always visits rows monotonically. Sweep each side
// of the eye from far to near, with wider spacing toward the horizon.
relief_sweep :: proc(
	r: ^sdl.Renderer,
	tex: ^sdl.Texture,
	c: ^Relief_Camera,
	heights: []f32,
	start, finish: f64,
	out: ^[dynamic]sdl.Vertex,
) -> bool {
	if start == finish {return true}
	widths, minimums := [3]int{7, 4, 12}, [3]int{32, 56, 20}
	columns :=
		2 * clamp(int(c.half_w) / widths[desk.prefs.detail], minimums[desk.prefs.detail], 120)
	storage := [2][241]Relief_Corner{}
	far_row, near_row := storage[0][:columns + 1], storage[1][:columns + 1]
	q := start
	relief_row(c, heights, q, far_row)
	for q != finish {
		ratio := abs(q) / c.radius
		step := max(
			max(0.25, min(c.grid.step * 0.5, max(abs(q), c.radius) * 0.08)),
			max(abs(q), c.radius * 0.35) * (7 + min(25, ratio * 4)) / clamp(c.focal, 450, 1080),
		)
		// Put a vertex on the target so zooming around it preserves its height.
		focus := c.radius * c.cosine
		if q > focus && q - step < focus && focus > finish {
			q = focus
		} else if start > finish {
			q = max(q - step, finish)
		} else {
			q = min(q + step, finish)
		}
		relief_row(c, heights, q, near_row)
		// SDL software merges adjacent triangles on flat water into rectangle
		// blits, losing the rotated UVs. Separate the two halves of each cell
		// while preserving far-to-near ordering between rows.
		for i in 0 ..< columns {
			relief_triangle(c, out, &far_row[i], &near_row[i], &near_row[i + 1])
		}
		for i in 0 ..< columns {
			relief_triangle(c, out, &far_row[i], &near_row[i + 1], &far_row[i + 1])
		}
		if len(out^) >= 12000 && !relief_submit(r, tex, out) {return false}
		far_row, near_row = near_row, far_row
	}
	return relief_submit(r, tex, out)
}

relief_draw :: proc(
	r: ^sdl.Renderer,
	a: Region,
	tex: ^sdl.Texture,
	heights: []f32,
	center: [2]f64,
	distance, yaw, pitch: f64,
	frame: ^raster.Frame = nil,
) -> bool {
	if r == nil || tex == nil {return false}
	c, ok := relief_camera(a, heights, center, distance, yaw, pitch)
	if !ok {return false}
	c.frame = frame
	// Limit the sweep to the terrain footprint and the camera's vertical field.
	tangent := c.half_h / c.focal
	clearance := c.altitude - view_floor()
	nearest := min(0.0, clearance * (c.cosine - tangent * c.sine) / (c.sine + tangent * c.cosine))
	farthest := c.radius + c.grid.extent * math.sqrt(2.0)
	if c.sine > tangent * c.cosine {
		farthest = min(
			farthest,
			clearance * (c.cosine + tangent * c.sine) / (c.sine - tangent * c.cosine),
		)
	}
	vertices := make([dynamic]sdl.Vertex, 0, 16384)
	defer delete(vertices)
	return(
		relief_sweep(r, tex, &c, heights, farthest, 0, &vertices) &&
		relief_sweep(r, tex, &c, heights, nearest, 0, &vertices) \
	)
}

terrain_depth :: proc(f: ^raster.Frame, a, b, d: Relief_Node) {
	raster.surface(
		f,
		{f32(a[0]), f32(a[1]), f32(a[2])},
		{f32(b[0]), f32(b[1]), f32(b[2])},
		{f32(d[0]), f32(d[1]), f32(d[2])},
		0,
		{},
	)
}
