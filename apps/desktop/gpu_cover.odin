// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/paa"
import "../../core/terrain"
import "base:runtime"
import "core:math"
import "core:strings"
import "core:thread"

// One job owns its PBO directory maps, decoded diffuse textures and back
// buffer. Only the render thread publishes completed windows. Moving the
// camera during a job coalesces requests to the latest position.
GPU_Cover_Stream :: struct {
	apron:                   [96][96]bool,
	patch_ready, has_apron:  bool,
	roads:                   ^Road_Layer,
	paved:                   []u8,
	worker:                  ^thread.Thread,
	storage:                 runtime.Allocator,
	reader:                  library.Index,
	path, entry, name, root: string,
	extent:                  f64,
	definitions:             terrain.Clutter,
	load_definitions:        bool,
	back:                    terrain.Surface_Window,
	borrowed:                ^terrain.Surface_Window,
	materials:               Ground_Materials,
	image:                   paa.Image,
	center:                  [2]f64,
	quality:                 int,
	baked, ready:            bool,
}

gpu_join_cover :: proc(j: ^GPU_Cover_Stream) {
	thread.join(j.worker)
	thread.destroy(j.worker)
	j.worker = nil
}

gpu_stop_cover :: proc(s: ^Scenery) {
	j := &s.cover_stream
	if j.worker != nil {gpu_join_cover(j)}
	if j.path == "" {return}
	library.destroy_reader(&j.reader)
	terrain.destroy_clutter(&j.definitions)
	terrain.destroy_surfaces(&j.back)
	destroy_ground_materials(&j.materials)
	delete(j.image.pixels)
	delete(j.paved)
	delete(j.path)
	delete(j.name)
	j^ = {}
}

// Bake the local material masks into a 96 m tile. Missing material data
// produces transparent pixels so the underlying satellite layer shows.
gpu_bake_cover :: proc(j: ^GPU_Cover_Stream, w: ^terrain.Surface_Window) {
	// Sample the 96 m footprint at 9.4 cm on normal and 6.25 cm on high.
	sizes := [3]int{1024, 1536, 512}
	side := sizes[j.quality]
	if j.image.width != side {
		delete(j.image.pixels)
		j.image = {side, side, make([]u8, side * side * 4)}
	}
	origin := j.center - [2]f64{48, 48}
	for y in 0 ..< side {
		for x in 0 ..< side {
			p := origin + [2]f64{f64(x) + 0.5, f64(side - y) - 0.5} * (96.0 / f64(side))
			rgb, weight := ground_colour(&j.materials, w, p, 0)
			i := (y * side + x) * 4
			for value, k in rgb {j.image.pixels[i + k] = u8(clamp(value, 0, 255))}
			j.image.pixels[i + 3] = 255 if weight > 0 else 0
		}
	}
}

gpu_load_cover :: proc(j: ^GPU_Cover_Stream) {
	context.allocator = j.storage
	if j.load_definitions {j.definitions = terrain.load_clutter(j.path, j.name, j.root)}
	w := j.borrowed
	if w == nil {
		w = &j.back
		if !terrain.prepare_surfaces(w, j.path, j.entry, j.extent, j.center) {return}
	}
	if !w.valid || !load_ground_materials(&j.materials, w, &j.reader, j.quality, 1) {return}
	gpu_bake_cover(j, w)
	n := j.image.width
	if len(j.paved) != n * n {
		delete(j.paved)
		j.paved = make([]u8, n * n)
	} else {for &v in j.paved {v = 0}}
	if j.has_apron {paint_apron(j)}
	paint_roads(j.roads, j.image, j.center - [2]f64{48, 48}, 96 / f64(n), j.paved)
	j.baked = true
}

gpu_publish_cover :: proc(s: ^Scenery) {
	j := &s.cover_stream
	gpu_join_cover(j)
	if j.load_definitions {
		install_grass(s, j.definitions)
		j.definitions = {}
		j.load_definitions = false
	}
	if j.borrowed == nil {s.cover.window, j.back = j.back, s.cover.window}
	j.borrowed = nil
	g := &s.gpu.ground
	if j.baked {
		g.close, j.image = j.image, g.close
		g.paved, j.paved = j.paved, g.paved
	} else {
		delete(g.close.pixels)
		delete(g.paved)
		g.paved = nil
		g.close = {}
	}
	g.quality = j.quality
	g.detail = j.center - [2]f64{48, 48}
	g.images[2] += 1
	j.ready = true
}

gpu_cover_center :: proc(c: ^Relief_Camera, focus: [2]f64) -> [2]f64 {
	// At altitude prefetch the orbit target, where a zoom will land.
	p := focus if c.radius > 85 else c.eye
	result: [2]f64
	for axis, i in p {result[i] = clamp(math.round(axis / 24) * 24, 0, c.grid.extent)}
	return result
}

gpu_cover :: proc(s: ^Scenery, c: ^Relief_Camera) -> bool {
	j := &s.cover_stream
	if j.worker != nil {
		if !thread.is_done(j.worker) {
			s.gpu.pending = true
			return s.cover.window.valid
		}
		gpu_publish_cover(s)
	}
	if c.radius > 300 {return false}
	if j.ready && s.cover.window.cell <= 0 {return false}
	center := gpu_cover_center(c, s.camera.center)
	if j.path == "" {
		path, entry, name := grass_source(s)
		if path == "" || entry == "" {return false}
		j.path, j.name = strings.clone(path), strings.clone(name)
		j.entry, j.root, j.extent = entry, s.root, c.grid.extent
		j.roads = &s.data.roads
		j.reader = library.fork_reader(&s.data.archive)
		j.storage = context.allocator
		j.load_definitions = !s.cover.initialized
	}
	delta := center - s.patch.origin
	span := f64(s.patch.image.width) * s.patch.metres
	ready := min(delta.x, delta.y) >= 48 && max(delta.x, delta.y) + 48 <= span
	if !j.ready ||
	   center != j.center ||
	   j.quality != desk.prefs.texture ||
	   (ready && !j.patch_ready && len(j.roads.airfield.aprons) > 0) {
		j.patch_ready = ready
		j.center, j.quality = center, desk.prefs.texture
		j.baked = false
		w := &s.cover.window
		if w.cell > 0 {
			key := [2]int {
				int(center.x / w.cell + 0.5) - 1,
				int((w.size - center.y) / w.cell + 0.5) - 1,
			}
			if key == w.key {j.borrowed = w}
		}
		j.has_apron = read_apron(j, &s.patch)
		j.worker = thread.create_and_start_with_poly_data(j, gpu_load_cover)
		s.gpu.pending = true
	}
	return s.cover.window.valid
}
