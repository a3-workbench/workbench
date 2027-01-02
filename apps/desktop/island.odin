// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Island_Map :: struct {
	atlas: ^sdl.Texture,
	size:  f64,
	name:  string,
}

stratis_cache: struct {
	atlas:     ^sdl.Texture,
	heights:   []f32,
	attempted: bool,
}

is_stratis :: proc(path: string) -> bool {
	return strings.equal_fold(os.ext(os.base(os.dir(path))), ".stratis")
}

island_map :: proc(v: ^Preview) -> Island_Map {
	if v.scene.stratis {return {stratis_cache.atlas, terrain.STRATIS_SIZE, "Stratis"}}
	if altis(v) {return {desk.background, terrain.WORLD_SIZE, "Altis"}}
	return {}
}

clear_stratis :: proc() {
	if stratis_cache.atlas != nil {sdl.DestroyTexture(stratis_cache.atlas)}
	delete(stratis_cache.heights)
	stratis_cache = {}
}

// Load once per visit. Returning to Altis frees the secondary texture and
// samples. An unreadable archive must not trigger more I/O on every redraw.
prepare_stratis :: proc(v: ^Preview, r: ^sdl.Renderer) {
	if !v.scene.stratis {
		if stratis_cache.attempted {clear_stratis()}
		return
	}
	if stratis_cache.attempted || scenery.root == "" {return}
	stratis_cache.attempted = true
	img, err := terrain.load_stratis(scenery.root)
	if err != "" {v.status = "Cannot load the Stratis satellite map."; return}
	defer delete(img.pixels)
	h, reason := terrain.load_stratis_heights(scenery.root)
	if reason != "" {v.status = "Cannot load Stratis elevations."; return}
	for &c in img.pixels {c = u8(min(255, f64(c) * 1.24 + 7))}
	terrain.shade_water(img, h, terrain.STRATIS_SIDE)
	atlas := sdl.CreateTexture(r, .RGBA32, .STATIC, i32(img.width), i32(img.height))
	if atlas == nil || !sdl.UpdateTexture(atlas, nil, raw_data(img.pixels), i32(img.width * 4)) {
		if atlas != nil {sdl.DestroyTexture(atlas)}
		delete(h)
		v.status = "Cannot create the Stratis map texture."
		return
	}
	stratis_cache.atlas = atlas
	stratis_cache.heights = h
}

has_elevation :: proc(v: ^Preview) -> bool {
	if v.scene.stratis {return len(stratis_cache.heights) > 0}
	return altis(v) && len(desk.heights) > 0
}

map_elevation :: proc(v: ^Preview, x, z: f64) -> (f64, bool) {
	height, ok := terrain_height(v, x, z)
	return max(0, height), ok
}

terrain_height :: proc(v: ^Preview, x, z: f64) -> (f64, bool) {
	if !has_elevation(v) {return 0, false}
	side, extent, h := int(terrain.HEIGHT_SIDE), f64(terrain.WORLD_SIZE), desk.heights
	if v.scene.stratis {side, extent, h = terrain.STRATIS_SIDE, terrain.STRATIS_SIZE, stratis_cache.heights}
	step := extent / f64(side)
	if len(h) != side * side || !(x >= 0 && x <= extent && z >= 0 && z <= extent) {return 0, false}
	u, w := min(x / step, f64(side - 1)), min(z / step, f64(side - 1))
	i, j := min(int(u), side - 2), min(int(w), side - 2)
	fx, fz := u - f64(i), w - f64(j)
	k := j * side + i
	s := f64(h[k]) * (1 - fx) + f64(h[k + 1]) * fx
	n := f64(h[k + side]) * (1 - fx) + f64(h[k + side + 1]) * fx
	return s * (1 - fz) + n * fz, true
}
