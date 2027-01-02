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

// Grow the model table once when the world's clutter definitions arrive.
// Preserve the previous GPU batch so picking and resident meshes remain valid.
install_grass :: proc(s: ^Scenery, definitions: terrain.Clutter) {
	c := &s.cover
	c.initialized = true
	c.definitions = definitions
	c.base = len(s.cache)
	if definitions.slot_count == 0 {return}
	cache := make([]Shape, c.base + definitions.slot_count)
	copy(cache, s.cache)
	for &item in s.gpu_batch.previous {
		idx := (uintptr(item) - uintptr(raw_data(s.cache))) / size_of(Shape)
		item = &cache[idx]
	}
	delete(s.cache)
	s.cache = cache
}

grass_source :: proc(s: ^Scenery) -> (path, entry, name: string) {
	path, entry, name = s.data.source.path, s.data.source.entry, island_cache.name
	if path == "" &&
	   s.root != "" {return fmt.tprintf("%s/map_altis.pbo", s.root), "Altis.wrp", "Altis"}
	return
}

prepare_grass :: proc(s: ^Scenery, center: [2]f64) -> bool {
	path, entry, name := grass_source(s)
	if path == "" || entry == "" {return false}
	if !s.cover.initialized {install_grass(s, terrain.load_clutter(path, name, s.root))}
	return terrain.prepare_surfaces(&s.cover.window, path, entry, active_grid().extent, center)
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
