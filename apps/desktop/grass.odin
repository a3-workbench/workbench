// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:math"

// The surface chooses the model. Only the placement within each world cell
// and its heading are randomized, independent of camera and tile origin.
grass_cell :: proc(x, y: int, spacing: f64) -> ([2]f64, u32) {
	h := u32(x) * 0x9e3779b1 ~ u32(y) * 0x85ebca77
	h = (h ~ (h >> 16)) * 0x7feb352d
	h = h ~ (h >> 15)
	return {
			spacing * (f64(x) + f64(h & 255) / 256),
			spacing * (f64(y) + f64((h >> 8) & 255) / 256),
		},
		h * 0x846ca68b
}

grass_pose :: proc(pos: [2]f64, h: f64, seed: u32, scale: f32) -> Placement {
	angle := f32(seed >> 16) * (2 * math.PI / 65536)
	s, c := math.sin(angle) * scale, math.cos(angle) * scale
	return {{c, 0, -s}, {0, scale, 0}, {s, 0, c}, {f32(pos.x), f32(h), f32(pos.y)}}
}

// Missing leaf textures would turn alpha-tested cards into solid rectangles.
grass_textured :: proc(shape: ^Shape) -> bool {
	if shape == nil ||
	   len(shape.geometry.faces) == 0 ||
	   len(shape.geometry.faces) > 1024 ||
	   len(shape.geometry.vertices) > 4096 ||
	   shape.radius > 5 ||
	   len(shape.materials.faces) != len(shape.geometry.faces) {return false}
	for idx in shape.materials.faces {
		if idx < 0 || idx >= len(shape.textures) || shape.textures[idx].width <= 0 {return false}
	}
	return true
}

draw_grass :: proc(s: ^Scenery, c: ^Relief_Camera) {
	if underwater_view || c.radius >= 60 {return}
	spacing := grass_spacing(s)
	if !(spacing >= 0.1 && spacing <= 10) {return}
	heights := active_heights()
	if c.grid.side < 2 || len(heights) != c.grid.side * c.grid.side {return}
	cx, cy := int(math.floor(c.eye.x / spacing)), int(math.floor(c.eye.y / spacing))
	reach := min(130, int(math.ceil(26 / spacing)))
	// Large tree and building meshes may have spent the scene's entire
	// overdraw allowance. Bound this optional pass separately.
	remaining := s.canvas.remaining
	defer s.canvas.remaining = remaining
	s.canvas.remaining = clamp(s.canvas.width * s.canvas.height * 16, 16_000_000, 48_000_000)
	budget := 120000
	// Work outwards so dense modded clutter exhausts its triangle budget
	// beyond the foreground. Each perimeter visits every cell exactly once.
	for ring in 0 ..= reach {
		for k in 0 ..< max(1, 8 * ring) {
			if s.canvas.remaining < 0 || budget <= 0 {return}
			x, y := grass_offset(ring, k)
			pos, seed := grass_cell(cx + x, cy + y, spacing)
			budget -= grass_instance(s, c, heights, pos, seed, budget)
		}
	}
}

grass_offset :: proc(ring, k: int) -> (int, int) {
	if ring == 0 {return 0, 0}
	t := k % (2 * ring) - ring
	switch k / (2 * ring) {
	case 0:
		return t, -ring
	case 1:
		return ring, t
	case 2:
		return -t, ring
	case:
		return -ring, -t
	}
}

// Stagger the far cutoff per cell. Keep the configured scale and full
// density underfoot while thinning distant ground cover before rasterization.
grass_visible :: proc(depth: f32, seed: u32) -> bool {
	if depth < 1 || depth >= 26 {return false}
	if depth <= 7 {return true}
	density := (26 - depth) / 19
	return f32((seed * 0x9e3779b1) >> 16) < 65536 * density * density * density
}

grass_instance :: proc(
	s: ^Scenery,
	c: ^Relief_Camera,
	heights: []f32,
	pos: [2]f64,
	seed: u32,
	budget: int,
) -> int {
	if pos.x < 0 || pos.y < 0 || pos.x >= c.grid.extent || pos.y >= c.grid.extent {return 0}
	delta := pos - c.eye
	if delta.x * delta.x + delta.y * delta.y > 26 * 26 {return 0}
	h, _ := relief_sample(heights, pos, c.grid)
	if h <= 0 {return 0}
	root := [3]f32{f32(pos.x), f32(h), f32(pos.y)}
	if !visible_sphere(c, root, 1.5) {return 0}
	q := camera_point(c, root)
	if road_at(s, pos) || !grass_visible(q.z, seed) {return 0}
	path, slot, scale := grass_model(s, pos, seed)
	if path == "" || slot < 0 || slot >= len(s.cache) || !(scale > 0 && scale <= 4) {return 0}
	shape := load_shape(s, slot, path)
	if !grass_textured(shape) || len(shape.geometry.faces) > budget {return 0}
	if !visible_sphere(c, root, shape.radius * scale) {return 0}
	m := &shape.geometry
	pose := grass_pose(pos, h, seed, scale)
	if s.gpu_batch.collecting {
		gpu_instance(&s.gpu_batch, shape, pose, raster.Clutter_ID)
		s.faces += len(m.faces)
		return len(m.faces)
	}
	if len(s.scratch) < len(m.vertices) {
		delete(s.scratch)
		s.scratch = make([]Projected, len(m.vertices))
	}
	draw_geometry(&s.canvas, c, m, pose, s.scratch, raster.Clutter_ID, shape.color, shape)
	s.faces += len(m.faces)
	return len(m.faces)
}
