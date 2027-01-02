// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import "core:math"

// Terrain uses the upper half of the cache key space. Reuse geometry until
// crossing a grid cell, moving the satellite window or editing elevation.
GPU_Ground :: struct {
	images:                [3]u64,
	vertices:              [dynamic]GPU_Vertex,
	center, patch, detail: [2]f64,
	water:                 bool,
	edits, quality:        int,
	serial:                u64,
	atlas, close:          paa.Image,
	instances:             [3]GPU_Instance,
}

gpu_altis: paa.Image

gpu_axis :: proc(i: int, step, extent: f64) -> f64 {
	t := f64(abs(i))
	// Retain uniform sampling around the focus, then expand to the map edge.
	d := t * step + max(0, t - 48) * max(0, t - 48) * step * 0.2
	if t > 80 {d += extent * math.pow((t - 80) / 16, 4)}
	return -d if i < 0 else d
}

gpu_grid :: proc(g: ^GPU_Ground, c: ^Relief_Camera, center: [2]f64, step: f64) {
	clear(&g.vertices)
	heights := active_heights()
	rows: [2][193]GPU_Vertex
	a, b := &rows[0], &rows[1]
	for j in -96 ..= 96 {
		z := clamp(center.y + gpu_axis(j, step, c.grid.extent), 0, c.grid.extent)
		for &v, i in b {
			x := clamp(center.x + gpu_axis(i - 96, step, c.grid.extent), 0, c.grid.extent)
			p := [2]f64{x, z}
			h, east, north := relief_gradient(heights, p, c.grid)
			v = {
				pos    = {f32(x), f32(h), f32(z)},
				normal = {-f32(east), 1, -f32(north)},
			}
		}
		if j > -96 && a[0].pos.z != b[0].pos.z {
			for i in 0 ..< 192 {
				if a[i].pos.x == a[i + 1].pos.x {continue}
				append(&g.vertices, a[i], b[i], b[i + 1], a[i], b[i + 1], a[i + 1])
			}
		}
		a, b = b, a
	}
}

// Bake the installed surface masks once per local window. Alpha holes
// expose the satellite image when a material is unavailable.
gpu_close_ground :: proc(s: ^Scenery, c: ^Relief_Camera, cover: bool) -> bool {
	if !cover || c.radius > 85 || !prepare_ground_materials(s, c) {return false}
	g := &s.gpu.ground
	center := [2]f64{math.round(c.eye.x / 24), math.round(c.eye.y / 24)} * 24
	origin := center - [2]f64{48, 48}
	if g.detail == origin && g.close.width > 0 && g.quality == desk.prefs.texture {return true}
	g.quality = desk.prefs.texture
	g.images[2] += 1
	g.detail = origin
	g.serial += 4
	side := 512
	if g.close.width == 0 {g.close = {side, side, make([]u8, side * side * 4)}}
	world_rows(s, c, gpu_bake_rows, side)
	return true
}

gpu_bake_rows :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	g := &s.gpu.ground
	origin, side := g.detail, g.close.width
	for y in first ..< end {
		for x in 0 ..< side {
			p := origin + [2]f64{f64(x) + 0.5, f64(side - y) - 0.5} * (96.0 / f64(side))
			rgb, w := ground_colour(&s.ground_materials, &s.cover.window, p, 0)
			i := (y * side + x) * 4
			for value, k in rgb {g.close.pixels[i + k] = u8(clamp(value, 0, 255))}
			g.close.pixels[i + 3] = 255 if w > 0 else 0
		}
	}
}

gpu_land :: proc(s: ^Scenery, c: ^Relief_Camera, cover: bool, out: ^[dynamic]GPU_Draw) {
	g := &s.gpu.ground
	step := clamp(c.grid.step * 0.5, 1, 8)
	center :=
		[2]f64{math.round(s.camera.center.x / step), math.round(s.camera.center.y / step)} * step
	if len(g.vertices) == 0 ||
	   g.center != center ||
	   g.water != underwater_view ||
	   g.edits != len(sculpt.changes) {
		g.center, g.water, g.edits = center, underwater_view, len(sculpt.changes)
		gpu_grid(g, c, center, step)
		g.serial += 4
	}
	p := &s.patch
	patch := prepare_patch(p, s.root, s.camera.center)
	if patch && g.patch != p.origin {g.images[1] += 1; g.patch = p.origin; g.serial += 4}
	close := gpu_close_ground(s, c, cover)
	atlas := g.atlas if secondary_active() else gpu_altis
	if atlas.width == 0 {atlas = p.image; g.images[0] = g.images[1]}
	images := [3]paa.Image{atlas, p.image, g.close}
	origins := [3][2]f64{{}, p.origin, g.detail}
	spans := [3]f64{c.grid.extent, f64(p.image.width) * p.metres, 96}
	// The nearest, most detailed material wins the strict depth test.
	for i := 2; i >= 0; i -= 1 {
		if (i == 2 && !close) ||
		   (i == 1 && !patch) ||
		   images[i].width == 0 ||
		   spans[i] <= 0 {continue}
		inst := &g.instances[i]
		inst.pose = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}, {}}
		inst.color = {f32(origins[i].x), f32(origins[i].y), 1 / f32(spans[i]), -1 - f32(i)}
		append(
			out,
			GPU_Draw {
				(u64(1) << 63) + g.serial + u64(i),
				g.vertices[:],
				g.instances[i:i + 1],
				images[i],
			},
		)
	}
}
