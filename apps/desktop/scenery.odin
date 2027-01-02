// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mesh"
import "../../core/mission"
import "../../core/odol"
import "../../core/paa"
import "../../core/raster"
import "../../core/terrain"
import "base:runtime"
import "core:fmt"
import "core:math"

import "core:strings"
import "core:thread"
import sdl "vendor:sdl3"

Terrain_Data :: struct {
	carrier:       Carrier,
	roads:         Road_Layer,
	skyline:       terrain.Spatial,
	mods:          string,
	sites:         [dynamic]int,
	storage:       runtime.Allocator,
	source:        terrain.World_Source,
	path, problem: string,
	world:         terrain.World,
	index:         terrain.Spatial,
	archive:       library.Index,
}

Scenery :: struct {
	models:           Model_Stream,
	cover_stream:     GPU_Cover_Stream,
	patch_stream:     GPU_Patch_Stream,
	gpu_batch:        GPU_Batch,
	gpu:              GPU_Scene,
	site:             int,
	find_site:        bool,
	cover:            Ground_Cover,
	ground_materials: Ground_Materials,
	resolved:         []raster.Pixel,
	rows:             [3]Row_Worker,
	images:           map[string]Surface_Image,
	base:             Terrain_Layer,
	placements:       [dynamic]Placed_Model,
	root:             string,
	plan, patch:      Patch,
	data:             Terrain_Data,
	worker:           ^thread.Thread,
	started:          bool,
	pose_slots:       map[int]int,
	cache:            []Shape,
	bytes, stamp:     int,
	canvas:           raster.Frame,
	texture:          ^sdl.Texture,
	scratch:          []Projected,
	ready:            bool,
	camera:           Orbit,
	drawn, faces:     int,
	settings:         Preferences,
	sun:              Sun_Map,
}

Shape :: struct {
	gpu_mesh:         ^GPU_Mesh,
	gpu_key:          u64,
	body, crouched:   bool,
	foot:             f32,
	geometry:         mesh.Mesh,
	materials:        odol.Materials,
	textures:         []paa.Image,
	color:            raster.Pixel,
	radius:           f32,
	attempted:        bool,
	cutouts:          [32]bool,
	deferred, denied: int,
	last, bytes:      int,
}
scenery: Scenery

read_scenery :: proc(d: ^Terrain_Data) {
	// Match the owner allocator for arrays released on the rendering thread.
	context.allocator = d.storage
	if d.source.path == "" {
		d.world, d.problem = terrain.load_objects(d.path)
		if d.problem != "" {return}
	} else if d.source.entry != "" {
		// Keep mission placements when the world has no supported object table.
		reason: string
		d.world, reason = terrain.source_objects(d.source.path, d.source.entry)
		if reason != "" {fmt.eprintln("Static scenery unavailable:", reason)}
	}
	d.sites = submerged_sites(&d.world)
	d.index = terrain.build_index(d.world.objects)
	d.skyline = skyline_index(&d.world)
	d.archive = library.open(d.path)
	library.mount_expansions(&d.archive, d.path)
	library.mount_world(&d.archive, d.source.path)
	base := len(d.archive.archives)
	library.mount_dependencies(&d.archive, d.mods)
	library.load_classes(&d.archive, base)
	d.carrier = load_carrier(&d.archive)
	load_road_layer(d)
}

finish_scenery :: proc(s: ^Scenery) {
	if s.worker == nil {return}
	thread.join(s.worker)
	thread.destroy(s.worker)
	s.worker = nil
	s.cache = make(
		[]Shape,
		len(s.data.world.models) * World_LODs +
		len(catalogue) +
		2 * len(s.data.archive.paths) +
		Pose_Capacity,
	)
	if s.data.problem != "" {fmt.eprintln(s.data.problem)}
}

release_scenery :: proc(s: ^Scenery) {
	if s == &scenery {desk.camera.section = 0}
	stop_streams(s)
	gpu_free_batch(&s.gpu_batch)
	gpu_release(&s.gpu)
	stop_rows(s)
	finish_scenery(s)
	for &shape in s.cache {free_shape(s, &shape)}
	delete(s.pose_slots)
	delete(s.cache)
	delete(s.data.sites)
	free_roads(&s.data.roads)
	destroy_cover(&s.cover)
	destroy_ground_materials(&s.ground_materials)
	delete(s.resolved)
	delete(s.images)
	delete(s.scratch)
	delete(s.placements)
	if s.base.texture != nil {sdl.DestroyTexture(s.base.texture)}
	terrain.destroy_source(&s.data.source)
	delete(s.data.mods)
	delete(s.data.path)
	release_patch(&s.plan)
	release_patch(&s.patch)
	terrain.destroy_world(&s.data.world)
	terrain.destroy_index(&s.data.skyline)
	terrain.destroy_index(&s.data.index)
	library.destroy(&s.data.archive)
	raster.destroy(&s.canvas)
	raster.destroy(&s.sun.frame)
	delete(s.sun.scratch)
	if s.texture != nil {sdl.DestroyTexture(s.texture)}
	s^ = {}
}

// Keep the UI responsive during the first WRP read. The worker exclusively
// owns Terrain_Data from launch until join, including all its string buffers.
scene_available :: proc(s: ^Scenery) -> bool {
	if !s.started {
		if s.data.path == "" && s.data.source.path == "" {return false}
		s.started = true
		s.data.mods = strings.clone(editor_mods())
		s.data.storage = context.allocator
		s.worker = thread.create_and_start_with_poly_data(&s.data, read_scenery)
	}
	if s.worker != nil {
		if !thread.is_done(s.worker) {return false}
		finish_scenery(s)
	}
	return s.data.problem == "" && len(s.cache) > 0
}

shape_color :: proc(path: string) -> raster.Pixel {
	switch {
	case plant_asset(path):
		return {100, 119, 74, 255}
	case strings.contains(path, "rocks"):
		return {155, 146, 128, 255}
	case strings.contains(path, "households") || strings.contains(path, "shops"):
		return {224, 209, 181, 255}
	case strings.contains(path, "industrial"):
		return {176, 184, 184, 255}
	case strings.contains(path, "walls"):
		return {176, 162, 140, 255}
	}
	return {178, 174, 158, 255}
}

evict_shapes :: proc(s: ^Scenery, required: int, publishing := false) -> bool {
	for s.bytes + required > 128 << 20 {
		oldest := s.stamp
		// While publishing queued loads, keep the previous frame resident.
		// Its visibility pass has not yet refreshed the per-shape stamps.
		if publishing {oldest -= 1}
		victim := -1
		for &shape, i in s.cache {
			if shape.bytes > 0 && shape.last < oldest {oldest = shape.last; victim = i}
		}
		if victim < 0 {return false}
		entry := &s.cache[victim]
		s.bytes -= entry.bytes
		free_shape(s, entry)
		entry^ = {}
	}
	return true
}

load_shape :: proc(
	s: ^Scenery,
	idx: int,
	path: string,
	compact := false,
	stance: mission.Stance = .Auto,
) -> ^Shape {
	shape := &s.cache[idx]
	if shape.deferred != 0 && shape.deferred == s.stamp {return nil}
	shape.last = s.stamp
	if shape.attempted {return shape if shape.bytes > 0 else nil}
	if s.gpu_batch.collecting {
		if shape.denied > 0 && shape.denied == s.stamp - 1 {
			shape.deferred, shape.denied = s.stamp, s.stamp
			return nil
		}
		request_model(s, idx, path, compact, stance)
		return nil
	}
	if !decode_shape(
		s,
		shape,
		idx,
		path,
		len(s.data.world.models) * World_LODs,
		desk.prefs.texture,
		compact,
		stance,
	) {return nil}
	if !evict_shapes(s, shape.bytes) {
		free_shape(s, shape)
		shape.deferred = s.stamp
		return nil
	}
	s.bytes += shape.bytes
	return shape
}

decode_shape :: proc(
	s: ^Scenery,
	shape: ^Shape,
	idx: int,
	path: string,
	world_slots, texture: int,
	compact: bool,
	stance: mission.Stance,
) -> bool {
	shape.attempted = true
	data, ok := library.read_model(&s.data.archive, path)
	if !ok {return false}
	defer delete(data)
	m: mesh.Mesh
	valid: bool
	if idx >= world_slots {
		m, valid = odol.parse(data, &shape.materials, compact)
		if valid && odol.head_proxy(data) {
			shape.body = true
		}
		if valid && (shape.body || ground_vehicle(path)) {
			for face in m.faces {for i in face {shape.foot = min(shape.foot, m.vertices[i].y)}}
		}
		if shape.body && stance == .Crouch {crouch_uniform(shape, &m)}
		if shape.body {relax_uniform(&m, stance)}
	} else {
		// World transforms use centred vertices even for the finest visual LOD.
		tier := idx % World_LODs
		m, valid = odol.scenery(data, tier, &shape.materials, tier == 2)
	}
	if !valid {odol.destroy_materials(&shape.materials); return false}
	bytes := cap(m.vertices) * size_of(mesh.Point) + cap(m.faces) * size_of([3]int)
	shape.geometry = m
	if strings.has_prefix(path, "a3/boat_f_jets/carrier_01/") &&
	   len(shape.materials.faces) == len(m.faces) {carrier_deck(shape)}
	bytes += bind_textures(s, shape, texture)
	shape.color = shape_color(path)

	shape.bytes = bytes
	for p in shape.geometry.vertices {
		shape.radius = max(shape.radius, p.x * p.x + p.y * p.y + p.z * p.z)
	}
	shape.radius = math.sqrt(shape.radius)
	return true
}

scene_cutoff :: proc() -> f64 {
	limits := [7]f64{950, 1700, 0, 350, 2500, 4000, 6000}
	return limits[desk.prefs.objects]
}

scene_begin :: proc(
	s: ^Scenery,
	a: Region,
	c: Orbit,
	hardware := false,
	mission_map: ^Mission_Map = nil,
) -> (
	frame: ^raster.Frame,
	visible: bool,
) {
	if c.distance > scene_cutoff() || !scene_available(s) {return nil, false}
	// Resolve actors after publishing the archive, before testing frame reuse.
	if mission_map != nil {update_placements(s, mission_map)}
	if s.settings.texture != desk.prefs.texture {
		stop_models(&s.models)
		for &shape in s.cache {free_shape(s, &shape)}
		s.bytes = 0
	}
	if s.ready &&
	   !s.gpu.pending &&
	   s.camera == c &&
	   s.settings == desk.prefs &&
	   s.canvas.width == a.w &&
	   s.canvas.height == a.h {return nil, true}
	s.ready = false
	if s.texture != nil && (s.canvas.width != a.w || s.canvas.height != a.h) {
		sdl.DestroyTexture(s.texture)
		s.texture = nil
	}
	if hardware {
		// Hardware picking traces a single ray. No screen-sized ID, depth or RGBA buffers.
		if a.w < 1 ||
		   a.h < 1 ||
		   a.w > 8192 ||
		   a.h > 8192 ||
		   a.w * a.h > 12_000_000 {return nil, false}
		if len(s.canvas.pixels) > 0 {raster.destroy(&s.canvas)}
		s.canvas.width, s.canvas.height = a.w, a.h
	} else if !raster.begin(&s.canvas, a.w, a.h) {return nil, false}
	s.camera, s.settings = c, desk.prefs
	s.drawn, s.faces = 0, 0
	s.stamp += 1
	return &s.canvas, true
}

scene_present :: proc(s: ^Scenery, r: ^sdl.Renderer, a: Region) -> bool {
	if !s.ready {
		c := s.camera
		cam, valid := relief_camera(a, active_heights(), c.center, c.distance, c.yaw, c.pitch)
		if !valid {return false}
		detail_surface(s, &cam)
		if underwater_view {world_rows(s, &cam, paint_seabed)}
		cover := cam.radius <= 150 && prepare_grass(s, cam.eye)
		if cover && prepare_ground_materials(s, &cam) {world_rows(s, &cam, paint_materials)}
		begin_sun(&s.sun, c)
		draw_placements(s, &cam)
		draw_world(s, &cam)
		if grass_enabled && !underwater_view && cam.radius < 60 && cover {draw_grass(s, &cam)}
		world_rows(s, &cam, atmosphere)
		if s.texture == nil {
			s.texture = sdl.CreateTexture(r, .RGBA32, .STREAMING, i32(a.w), i32(a.h))
			if s.texture == nil {return false}
			sdl.SetTextureBlendMode(s.texture, sdl.BLENDMODE_BLEND)
			sdl.SetTextureScaleMode(s.texture, .NEAREST)
		}
		if !sdl.UpdateTexture(
			s.texture,
			nil,
			raw_data(resolve_frame(s, &cam)),
			i32(a.w) * 4,
		) {return false}
		s.ready = true
	}
	dest := sdl.FRect{f32(a.x), f32(a.y), f32(a.w), f32(a.h)}
	return sdl.RenderTexture(r, s.texture, nil, &dest)
}
