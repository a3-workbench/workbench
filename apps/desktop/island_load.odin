// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import "../../core/terrain"
import "base:runtime"
import "core:os"
import "core:strings"
import "core:thread"
import sdl "vendor:sdl3"

Island_Load :: struct {
	window:                       terrain.Window_Source,
	storage:                      runtime.Allocator,
	addons, name, extra, problem: string,
	source:                       terrain.World_Source,
	h:                            terrain.Heightmap,
	img:                          paa.Image,
	shaded:                       bool,
}

island_job: Island_Load
island_worker: ^thread.Thread

read_island :: proc(d: ^Island_Load) {
	context.allocator = d.storage
	d.source, d.problem = terrain.find_world(d.addons, d.name, d.extra)
	if d.problem != "" {return}
	d.h, d.problem = terrain.load_heightmap(d.source.path, d.source.entry)
	if d.problem != "" {return}
	d.img, d.problem = terrain.load_imagery(d.source.path, d.source.entry, d.h.size, &d.window)
	if d.problem != "" {
		d.img = terrain.relief_image(d.h.samples, d.h.side, d.h.size)
		d.problem = ""
		d.shaded = true
	} else {
		for &c in d.img.pixels {c = u8(min(255, f64(c) * 1.24 + 7))}
		terrain.shade_water(d.img, d.h.samples, d.h.side)
	}
}

join_island :: proc() {
	if island_worker == nil {return}
	thread.join(island_worker)
	thread.destroy(island_worker)
	island_worker = nil
}

free_island_job :: proc() {
	join_island()
	terrain.destroy_window(&island_job.window)
	delete(island_job.img.pixels)
	delete(island_job.h.samples)
	terrain.destroy_source(&island_job.source)
	delete(island_job.extra)
	delete(island_job.addons)
	delete(island_job.name)
	island_job = {}
}

switch_scenery :: proc(source: terrain.World_Source) {
	root := strings.clone(scenery.root)
	release_scenery(&scenery)
	scenery.data.path = root
	scenery.root = root
	scenery.data.source = source
}

clear_island :: proc() {
	leave_underwater()
	free_island_job()
	if island_cache.name == "" {return}
	reset_sculpt()
	if island_cache.atlas != nil {sdl.DestroyTexture(island_cache.atlas); switch_scenery({})}
	terrain.destroy_window(&island_cache.window)
	delete(island_cache.heights)
	delete(island_cache.name)
	island_cache = {}
	scenery.ready = false
	scenery.base.valid = false
	scenery.sun.reusable = false
}

start_island :: proc(v: ^Preview, name, extra: string) {
	clear_island()
	desk.mode = .Map_View
	desk.previewing = false
	island_cache.name = strings.clone(name)
	island_job = {
		storage = context.allocator,
		addons  = strings.clone(scenery.root),
		name    = strings.clone(name),
		extra   = strings.clone(extra),
	}
	island_worker = thread.create_and_start_with_poly_data(&island_job, read_island)
	v.status = "Loading terrain…"
}

finish_island :: proc(v: ^Preview, r: ^sdl.Renderer) {
	join_island()
	d := &island_job
	defer free_island_job()
	if d.problem != "" || len(d.img.pixels) == 0 {
		v.status = "Terrain unavailable. Drop the matching mod folder, PBO or WRP."
		return
	}
	atlas := sdl.CreateTexture(r, .RGBA32, .STATIC, i32(d.img.width), i32(d.img.height))
	if atlas == nil ||
	   !sdl.UpdateTexture(atlas, nil, raw_data(d.img.pixels), i32(d.img.width * 4)) {
		if atlas != nil {sdl.DestroyTexture(atlas)}
		v.status = "Cannot create the map texture."
		return
	}
	switch_scenery(d.source)
	d.source = {}
	island_cache.window = d.window
	d.window = {}
	island_cache.atlas = atlas
	island_cache.grid = {d.h.side, d.h.size, d.h.size / f64(d.h.side)}
	island_cache.heights = d.h.samples
	if d.shaded {
		// Reproject relief through the depth buffer to avoid nearest-neighbour blocks.
		scenery.patch.image = d.img
		scenery.patch.metres = d.h.size / f64(d.img.width)
		d.img = {}
	}
	if gpu_supported(r) && len(d.img.pixels) > 0 {scenery.gpu.ground.atlas = d.img; d.img = {}}
	d.h.samples = nil
	scenery.ready = false
	scenery.base.valid = false
	scenery.sun.reusable = false
	desk.satellite = true
	if len(v.scene.points) == 0 {
		v.scene.origin = {d.h.size / 2, d.h.size / 2}
		v.scene.center = v.scene.origin
		v.scene.span = {d.h.size, d.h.size}
		v.scene.zoom = 1
	}
	v.status = "Shaded relief from local elevations." if d.shaded else "Terrain loaded."
}

// The worker owns all its inputs until join. Never publish a delayed result
// into a document opened while an unrelated world was loading.
prepare_island :: proc(v: ^Preview, r: ^sdl.Renderer, wait := false) {
	name := world_name(v.path)
	if island_worker != nil {
		if !wait && !thread.is_done(island_worker) {return}
		if strings.equal_fold(name, island_cache.name) {finish_island(v, r); return}
		clear_island()
	}
	if strings.equal_fold(name, island_cache.name) {return}
	if island_cache.name != "" {clear_island()}
	if name == "" || altis(v) {return}
	extra := os.get_env("A3WB_WORLDS", context.temp_allocator)
	if scenery.root == "" && extra == "" {return}
	start_island(v, name, extra)
	if wait {finish_island(v, r)}
}
