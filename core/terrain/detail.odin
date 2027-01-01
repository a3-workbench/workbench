// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:os"
import "core:strings"

DETAIL_TILES :: 4
DETAIL_SIZE :: DETAIL_TILES * CELL

// Each 4x4 window has one tile per cache slot. Panning by one tile reuses
// twelve decoded images, with no search, sorting or unbounded cache growth.
Detail :: struct {
	root:  string,
	files: [4]^os.File,
	table: []pbo.Entry,
	tiles: [DETAIL_TILES][DETAIL_TILES]Detail_Tile,
}

Detail_Tile :: struct {
	key:   int,
	image: paa.Image,
}

destroy_detail :: proc(d: ^Detail) {
	for row in d.tiles {
		for tile in row {delete(tile.image.pixels)}
	}
	for file in d.files {
		if file != nil {os.close(file)}
	}
	delete(d.root)
	delete(d.table)
	d^ = {}
}

@(private)
detail_quadrant :: proc(d: ^Detail, q: int) -> bool {
	if d.files[q] != nil {return true}
	names := QUADRANTS
	path := fmt.tprintf("%s/%s", d.root, names[q])
	index, reason := pbo.open(path)
	if reason != "" {return false}
	defer pbo.destroy(&index)
	n := 0
	for entry in index.entries {
		x, y, ok := tile_name(entry.name)
		if !ok {continue}
		if y / 32 * 2 + x / 32 != q ||
		   entry.stored_size == 0 ||
		   d.table[y * GRID + x].stored_size != 0 {return false}
		ref := &d.table[y * GRID + x]
		ref^ = entry
		ref.name = "" // The header containing the name is released on return.
		n += 1
	}
	if n == 0 {return false}
	file, err := os.open(path)
	if err != nil {return false}
	d.files[q] = file
	return true
}

@(private)
detail_tile :: proc(d: ^Detail, x, y: int) -> (paa.Image, bool) {
	key := y * GRID + x
	slot := &d.tiles[y % DETAIL_TILES][x % DETAIL_TILES]
	if slot.key == key + 1 {return slot.image, true}
	q := y / 32 * 2 + x / 32
	if !detail_quadrant(d, q) {return {}, false}
	ref := d.table[key]
	tile: paa.Image
	if ref.stored_size != 0 {
		decoded, err := read_mip(d.files[q], ref, 0)
		if err != "" {return {}, false}
		tile = decoded
	}
	delete(slot.image.pixels)
	slot^ = {key + 1, tile}
	return tile, true
}

// Nearest tile boundary to the requested centre, clamped at the map edges.
// The returned grid coordinate is the northwestern tile, as in the PBO.
@(private)
detail_origin :: proc(east, north: f64) -> (int, int, bool) {
	if !(east >= 0 && east <= WORLD_SIZE && north >= 0 && north <= WORLD_SIZE) {return 0, 0, false}
	x := clamp(int(east / CELL + 0.5) - DETAIL_TILES / 2, 0, GRID - DETAIL_TILES)
	y := clamp(int((WORLD_SIZE - north) / CELL + 0.5) - DETAIL_TILES / 2, 0, GRID - DETAIL_TILES)
	return x, y, true
}

// One metre per pixel, north up, with the southwest corner in world metres.
// The caller owns pixels independently of the cache. Missing satellite entries
// represent the same shared seabed material as the overview.
detail_image :: proc(d: ^Detail, addons: string, east, north: f64) -> (paa.Image, [2]f64, bool) {
	x0, y0, valid := detail_origin(east, north)
	if !valid || addons == "" {return {}, {}, false}
	if addons != d.root {
		destroy_detail(d)
		d.root = strings.clone(addons)
		d.table = make([]pbo.Entry, GRID * GRID)
	}
	out := new_ocean(DETAIL_SIZE)
	for y in 0 ..< DETAIL_TILES {
		for x in 0 ..< DETAIL_TILES {
			image, ok := detail_tile(d, x0 + x, y0 + y)
			if !ok {
				delete(out.pixels)
				destroy_detail(d)
				return {}, {}, false
			}
			if image.width > 0 {blit(out, image, x, y, 0)}
		}
	}
	return out, {f64(x0 * CELL), f64((GRID - y0 - DETAIL_TILES) * CELL)}, true
}
