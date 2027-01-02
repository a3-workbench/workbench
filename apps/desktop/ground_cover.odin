// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:fmt"

Ground_Cover :: struct {
	initialized: bool,
	base:        int,
	definitions: terrain.Clutter,
	window:      terrain.Surface_Window,
}

destroy_cover :: proc(c: ^Ground_Cover) {
	terrain.destroy_clutter(&c.definitions)
	terrain.destroy_surfaces(&c.window)
	c^ = {}
}

prepare_grass :: proc(s: ^Scenery, center: [2]f64) -> bool {
	c := &s.cover
	path, entry, name := s.data.source.path, s.data.source.entry, island_cache.name
	if path == "" {
		if s.root == "" {return false}
		path, entry, name = fmt.tprintf("%s/map_altis.pbo", s.root), "Altis.wrp", "Altis"
	}
	if entry == "" {return false}
	if !c.initialized {
		c.initialized = true
		c.definitions = terrain.load_clutter(path, name, s.root)
		c.base = len(s.cache)
		if c.definitions.slot_count > 0 {
			// Expanding the shape table invalidates the previous frame's borrowed pointers.
			for item in s.gpu_batch.previous {gpu_free_mesh(item)}
			clear(&s.gpu_batch.previous)
			cache := make([]Shape, c.base + c.definitions.slot_count)
			copy(cache, s.cache)
			delete(s.cache)
			s.cache = cache
		}
	}
	return terrain.prepare_surfaces(&c.window, path, entry, active_grid().extent, center)
}

grass_spacing :: proc(s: ^Scenery) -> f64 {return f64(s.cover.definitions.spacing)}

grass_model :: proc(s: ^Scenery, pos: [2]f64, seed: u32) -> (string, int, f32) {
	c := &s.cover
	surface := terrain.surface_at(&c.window, pos)
	if surface == "" {return "", -1, 0}
	chance := f32(seed & 65535) / 65536
	for model in terrain.clutter_models(&c.definitions, surface) {
		if chance < model.weight {
			factor := f32((seed * 0x7feb352d) >> 16) / 65535
			size := model.scale_min + (model.scale_max - model.scale_min) * factor
			return model.path, c.base + model.slot, size
		}
		chance -= model.weight
	}
	return "", -1, 0
}
