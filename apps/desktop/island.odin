// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/project"
import "../../core/terrain"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Island_Map :: struct {
	atlas: ^sdl.Texture,
	size:  f64,
	name:  string,
}

island_cache: struct {
	window:  terrain.Window_Source,
	name:    string,
	atlas:   ^sdl.Texture,
	heights: []f32,
	grid:    Terrain_Grid,
}

world_name :: proc(path: string) -> string {
	if path == "" {return "Altis"}
	ext := os.ext(os.base(os.dir(path)))
	if len(ext) < 2 || !project.valid_world(ext[1:]) {return ""}
	return ext[1:]
}

island_map :: proc(v: ^Preview) -> Island_Map {
	if altis(v) {return {desk.background, terrain.WORLD_SIZE, "Altis"}}
	if island_cache.atlas != nil && strings.equal_fold(island_cache.name, world_name(v.path)) {
		return {island_cache.atlas, island_cache.grid.extent, island_cache.name}
	}
	return {}
}

secondary_active :: proc() -> bool {return island_cache.atlas != nil}

active_grid :: proc() -> Terrain_Grid {
	return island_cache.grid if secondary_active() else altis_grid
}

grid_for :: proc(heights: []f32) -> Terrain_Grid {
	if secondary_active() &&
	   raw_data(heights) == raw_data(island_cache.heights) {return island_cache.grid}
	return altis_grid
}

active_heights :: proc() -> []f32 {return(
		island_cache.heights if secondary_active() else desk.heights \
	)}
active_atlas :: proc() -> ^sdl.Texture {return(
		island_cache.atlas if secondary_active() else desk.background \
	)}

has_elevation :: proc(v: ^Preview) -> bool {
	return island_map(v).atlas != nil && len(active_heights()) > 0
}

map_elevation :: proc(v: ^Preview, x, z: f64) -> (f64, bool) {
	height, ok := terrain_height(v, x, z)
	if underwater_view {return height, ok}
	return max(0, height), ok
}

terrain_height :: proc(v: ^Preview, x, z: f64) -> (f64, bool) {
	if !has_elevation(v) {return 0, false}
	grid := active_grid()
	side, extent, h, step := grid.side, grid.extent, active_heights(), grid.step
	if len(h) != side * side || !(x >= 0 && x <= extent && z >= 0 && z <= extent) {return 0, false}
	u, w := min(x / step, f64(side - 1)), min(z / step, f64(side - 1))
	i, j := min(int(u), side - 2), min(int(w), side - 2)
	fx, fz := u - f64(i), w - f64(j)
	k := j * side + i
	s := f64(h[k]) * (1 - fx) + f64(h[k + 1]) * fx
	n := f64(h[k + side]) * (1 - fx) + f64(h[k + side + 1]) * fx
	return s * (1 - fz) + n * fz, true
}
