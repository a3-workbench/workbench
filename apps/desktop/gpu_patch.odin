// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "base:runtime"
import "core:thread"

// Keep one published patch, one possible successor and a single in-flight
// read. The worker owns the Altis tile cache, including all file cursors.
GPU_Patch_Stream :: struct {
	worker:   ^thread.Thread,
	job:      GPU_Patch_Job,
	cached:   Patch,
	last:     [2]f64,
	tracking: bool,
}

GPU_Patch_Job :: struct {
	roads:   ^Road_Layer,
	storage: runtime.Allocator,
	window:  terrain.Window_Source,
	detail:  terrain.Detail,
	root:    string,
	size:    int,
	grid:    Terrain_Grid,
	heights: []f32,
	offset:  [2]int,
	result:  Patch,
}

gpu_patch_bounds :: proc(w: ^terrain.Window_Source, center: [2]f64) -> (Patch, int) {
	if w != nil {
		key, size, origin := terrain.window_bounds(w, center)
		return Patch{key = key, metres = w.metres, origin = origin}, size
	}
	for x in center {if !(x >= 0 && x <= terrain.WORLD_SIZE) {return {}, 0}}
	half :: terrain.DETAIL_TILES / 2
	x := clamp(int(center.x / terrain.CELL + 0.5) - half, 0, terrain.GRID - terrain.DETAIL_TILES)
	y := clamp(
		int((terrain.WORLD_SIZE - center.y) / terrain.CELL + 0.5) - half,
		0,
		terrain.GRID - terrain.DETAIL_TILES,
	)
	origin := [2]f64 {
		f64(x * terrain.CELL),
		f64((terrain.GRID - y - terrain.DETAIL_TILES) * terrain.CELL),
	}
	return Patch{key = {x, y}, metres = 1, origin = origin}, terrain.DETAIL_SIZE
}

// Copy only the bilinear footprint. Sculpting or unloading the heightmap
// while a tile is being decoded cannot change the worker's input.
gpu_patch_snapshot :: proc(j: ^GPU_Patch_Job, h: []f32, grid: Terrain_Grid) {
	n := grid.side
	width := min(n, int(f64(j.size) * j.result.metres / grid.step) + 3)
	for coord, i in j.result.origin {j.offset[i] = clamp(int(coord / grid.step), 0, n - width)}
	j.grid = {width, f64(width) * grid.step, grid.step}
	if len(j.heights) != width * width {
		delete(j.heights)
		j.heights = make([]f32, width * width)
	}
	for row in 0 ..< width {
		src := (j.offset.y + row) * n + j.offset.x
		copy(j.heights[row * width:][:width], h[src:][:width])
	}
}

gpu_read_patch :: proc(j: ^GPU_Patch_Job) {
	context.allocator = j.storage
	p := &j.result
	p.loaded = true
	ok: bool
	if j.window.metres > 0 {
		p.image, ok = terrain.window_image(&j.window, p.key, j.size)
	} else {
		middle := p.origin + [2]f64{terrain.DETAIL_SIZE / 2, terrain.DETAIL_SIZE / 2}
		p.image, _, ok = terrain.detail_image(&j.detail, j.root, middle.x, middle.y)
	}
	if !ok {return}
	local := p.origin - [2]f64{f64(j.offset.x), f64(j.offset.y)} * j.grid.step
	tone_patch(p.image, local, j.heights, j.grid, p.metres, j.offset)
	paint_roads(j.roads, p.image, p.origin, p.metres)
}

gpu_join_patch :: proc(stream: ^GPU_Patch_Stream) {
	if stream.worker == nil {return}
	thread.join(stream.worker)
	thread.destroy(stream.worker)
	stream.worker = nil
	release_patch(&stream.cached)
	stream.cached = stream.job.result
	stream.job.result = {}
}

gpu_stop_patch :: proc(s: ^Scenery) {
	stream := &s.patch_stream
	gpu_join_patch(stream)
	release_patch(&stream.cached)
	terrain.destroy_detail(&stream.job.detail)
	delete(stream.job.heights)
	stream^ = {}
}

gpu_patch :: proc(s: ^Scenery, c: ^Relief_Camera) -> bool {
	stream := &s.patch_stream
	p := &s.patch
	w: ^terrain.Window_Source
	if secondary_active() {w = &island_cache.window} else if s.root == "" {return false}
	center := s.camera.center
	request, size := gpu_patch_bounds(w, center)
	if size == 0 {return p.image.width > 0}
	velocity := center - stream.last
	moving := stream.tracking && velocity != [2]f64{}
	stream.last, stream.tracking = center, true
	if stream.worker != nil {
		if !thread.is_done(stream.worker) {
			s.gpu.pending = true
			return p.image.width > 0
		}
		gpu_join_patch(stream)
	}
	if stream.cached.loaded && stream.cached.key == request.key {
		stream.cached, p^ = p^, stream.cached
	}
	if p.loaded && p.key == request.key {
		if !moving {return p.image.width > 0}
		// Predict twelve frames ahead, capped at one tile to avoid speculative
		// reads across a teleport. Do not evict the active texture until needed.
		ahead := center
		step := f64(terrain.CELL) if w == nil else 320 * w.metres
		for speed, i in velocity {ahead[i] += clamp(12 * speed, -step, step)}
		request, size = gpu_patch_bounds(w, ahead)
		if size == 0 ||
		   request.key == p.key ||
		   (stream.cached.loaded && stream.cached.key == request.key) {return p.image.width > 0}
	}
	j := &stream.job
	j.roads = &s.data.roads
	j.storage = context.allocator
	j.result, j.size, j.root = request, size, s.root
	// Window paths and tile records are immutable until clear_island joins
	// the stream via release_scenery. Each read opens independent file handles.
	if w != nil {j.window = w^}
	gpu_patch_snapshot(j, active_heights(), c.grid)
	stream.worker = thread.create_and_start_with_poly_data(j, gpu_read_patch)
	s.gpu.pending = true
	return p.image.width > 0
}
