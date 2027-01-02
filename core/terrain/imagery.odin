// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

Satellite_Transform :: struct {
	scale, inset, north: f64,
}

Satellite_Tile :: struct {
	x, y, archive: int,
	record:        pbo.Entry,
}

Satellite_Set :: struct {
	tiles:                      [dynamic]Satellite_Tile,
	uv:                         Satellite_Transform,
	side, grid, material_bytes: int,
}

satellite_sibling :: proc(stem, name: string) -> bool {
	if len(stem) == 0 ||
	   !strings.has_prefix(name, stem) ||
	   !strings.has_suffix(name, ".pbo") ||
	   len(name) <= len(stem) + 4 {return false}
	s := name[len(stem):len(name) - 4]
	for base in ([]string{"_layers", "_data_layers"}) {
		if s == base {return true}
		if !strings.has_prefix(s, base) || len(s) != len(base) + 6 {continue}
		tail := s[len(base):]
		if tail[0] != '_' || tail[3] != '_' {continue}
		for i in ([]int{1, 2, 4, 5}) {if tail[i] < '0' || tail[i] > '9' {return false}}
		return true
	}
	return false
}

// The first northwestern material stores a worldPos transform on the terrain
// mask and colour layers. Require a matching vertical scale and world extent.
satellite_transform :: proc(data: []u8) -> Satellite_Transform {
	s := string(data)
	if !strings.has_prefix(s, "\x00raP") {return {}}
	start := strings.index(s, "worldPos\x00")
	if start < 0 {return {}}
	s = s[start:min(len(s), start + 192)]
	start = strings.index(s, "uvTransform\x00")
	if start < 0 {return {}}
	s = s[start:min(len(s), start + 160)]
	a := strings.index(s, "aside\x00\x03\x01")
	b := strings.index(s, "up\x00\x03")
	c := strings.index(s, "pos\x00\x03\x01")
	if a < 0 ||
	   b <= a ||
	   c <= b ||
	   c + 15 > len(s) ||
	   a + 12 > b ||
	   b + 19 > c ||
	   s[b + 14] != 1 ||
	   s[c + 10] != 1 {return {}}
	read_float := proc(s: string, n: int) -> f64 {
		bits := u32(read_le(transmute([]u8)s[n:n + 4]))
		return f64(transmute(f32)bits)
	}
	scale := read_float(s, a + 8)
	if scale != read_float(s, b + 15) {return {}}
	return {scale, read_float(s, c + 6), read_float(s, c + 11)}
}

satellite_leaf :: proc(name: string) -> string {
	for i := len(name) - 1; i >= 0; i -= 1 {
		if name[i] == '\\' || name[i] == '/' {return name[i + 1:]}
	}
	return name
}

index_satellite :: proc(set: ^Satellite_Set, path, world: string, id: int) -> string {
	index, problem := pbo.open_terrain(path)
	if problem != "" {return problem}
	defer pbo.destroy(&index)
	file, err := os.open(path)
	if err != nil {return "cannot open layer archive"}
	defer os.close(file)
	found := false
	for record in index.entries {
		name := satellite_leaf(record.name)
		if strings.equal_fold(os.ext(name), ".wrp") {
			if id != 0 ||
			   found ||
			   !strings.equal_fold(record.name, world) {return "ambiguous terrain archive"}
			found = true
		}
		if len(name) >= 10 &&
		   strings.equal_fold(name[:9], "P_000-000") &&
		   strings.equal_fold(os.ext(name), ".rvmat") {
			set.material_bytes += int(record.stored_size)
			if set.material_bytes > 4 << 20 ||
			   record.compressed ||
			   record.stored_size == 0 ||
			   record.stored_size > 65536 {return "unsupported satellite material"}
			data := make([]u8, int(record.stored_size))
			defer delete(data)
			n, problem := os.read_full_at(file, data, record.offset)
			if n != len(data) || problem != nil {return "incomplete satellite material"}
			uv := satellite_transform(data)
			if uv == {} || (set.uv != {} && uv != set.uv) {return "unknown satellite transform"}
			set.uv = uv
		}
		if len(name) != 17 ||
		   !strings.equal_fold(name[:2], "s_") ||
		   !strings.equal_fold(name[9:], "_lco.paa") {continue}
		x, y, ok := tile_name(strings.to_lower(name, context.temp_allocator))
		if !ok ||
		   len(set.tiles) >= GRID * GRID ||
		   record.compressed ||
		   record.stored_size < 116 {return "unsupported satellite grid"}
		if set.side == 0 {
			header: [4]u8
			n, problem := os.read_full_at(file, header[:], record.offset + 112)
			if n != 4 || problem != nil {return "missing satellite dimensions"}
			side := read_le(header[:2]) & 0x7fff
			if side != read_le(header[2:]) ||
			   side < 4 ||
			   side > 2048 ||
			   (side & (side - 1)) != 0 {return "invalid tile dimensions"}
			if side != 4 {set.side = side}
		}
		set.grid = max(set.grid, x + 1, y + 1)
		entry := record
		entry.name = ""
		append(&set.tiles, Satellite_Tile{x, y, id, entry})
	}
	if id == 0 && !found {return "missing world in satellite archive"}
	return ""
}

Mosaic :: struct {
	lod, pad, cell, width: int,
}

satellite_layout :: proc(set: Satellite_Set, size: f64) -> (Mosaic, bool) {
	uv := set.uv
	side := set.side
	if !(side >= 32 &&
		   side <= 2048 &&
		   uv.scale > 0 &&
		   uv.scale <= 1 &&
		   uv.inset >= 0 &&
		   uv.inset <= 0.25 &&
		   size > 0 &&
		   size <= 1e6 &&
		   abs(uv.north - uv.inset - size * uv.scale) < 0.0001) {return {}, false}
	border := uv.inset * f64(side)
	width := uv.scale * size * f64(side)
	if abs(border - math.round(border)) > 0.001 ||
	   abs(width - math.round(width)) > 0.1 {return {}, false}
	pad := int(math.round(border))
	cell := side - 2 * pad
	pixels := int(math.round(width))
	if cell <= 0 ||
	   pixels <= 0 ||
	   (pixels + cell - 1) / cell != set.grid ||
	   len(set.tiles) != set.grid * set.grid {return {}, false}
	lod := 0
	for pixels > 4096 {
		if pixels % 2 != 0 || cell % 2 != 0 || lod >= 6 {return {}, false}
		lod += 1; pad /= 2; cell /= 2; pixels /= 2
	}
	return {lod, pad, cell, pixels}, true
}

copy_satellite :: proc(out, tile: paa.Image, m: Mosaic, x, y: int) {
	// The final row and column can extend past the southern and eastern edges.
	w := min(m.cell, out.width - x * m.cell)
	h := min(m.cell, out.height - y * m.cell)
	for row in 0 ..< h {
		dst := ((y * m.cell + row) * out.width + x * m.cell) * 4
		if tile.width == 4 {
			for col in 0 ..< w {
				src := ((row % 4) * 4 + col % 4) * 4
				copy(out.pixels[dst + col * 4:][:4], tile.pixels[src:src + 4])
			}
		} else {
			src := ((row + m.pad) * tile.width + m.pad) * 4
			copy(out.pixels[dst:dst + 4 * w], tile.pixels[src:src + 4 * w])
		}
	}
}

build_satellite :: proc(set: Satellite_Set, paths: []string, out: paa.Image, m: Mosaic) -> string {
	seen: [GRID][GRID]bool
	for path, id in paths {
		file, err := os.open(path)
		if err != nil {return "cannot reopen satellite archive"}
		defer os.close(file)
		for tile in set.tiles {
			if tile.archive != id {continue}
			if seen[tile.y][tile.x] {return "duplicate satellite tile"}
			seen[tile.y][tile.x] = true
			image, reason := read_mip(file, tile.record, m.lod, set.side)
			if reason != "" {return reason}
			copy_satellite(out, image, m, tile.x, tile.y)
			delete(image.pixels)
		}
	}
	return ""
}

// Read only the WRP archive and same-stem layer siblings. Material paths
// never select files. Caller owns the returned north-up RGBA pixels.
load_imagery :: proc(
	path, entry: string,
	size: f64,
	window: ^Window_Source = nil,
) -> (
	paa.Image,
	string,
) {
	if entry == "" || !strings.equal_fold(os.ext(path), ".pbo") {return {}, "expected WRP archive"}
	dir := os.dir(path)
	files, err := os.read_directory_by_path(dir, 8192, context.allocator)
	defer os.file_info_slice_delete(files, context.allocator)
	if (err != nil && err != .EOF) ||
	   len(files) >= 8192 {return {}, "cannot enumerate satellite archives"}
	stem := strings.to_lower(os.base(path[:len(path) - 4]), context.temp_allocator)
	alternate := strings.trim_suffix(stem, "_terrain")
	paths := make([dynamic]string)
	defer delete(paths)
	append(&paths, path)
	for file in files {
		if file.type != .Regular || !strings.equal_fold(os.ext(file.name), ".pbo") {continue}
		name := strings.to_lower(file.name, context.temp_allocator)
		if !satellite_sibling(stem, name) && !satellite_sibling(alternate, name) {continue}
		if len(paths) >= 20 {return {}, "too many layer archives"}
		append(&paths, fmt.tprintf("%s/%s", dir, file.name))
	}
	set: Satellite_Set
	defer delete(set.tiles)
	for archive, i in paths {
		if issue := index_satellite(&set, archive, entry, i); issue != "" {return {}, issue}
	}
	m, ok := satellite_layout(set, size)
	if !ok {return {}, "missing tiles or inconsistent satellite dimensions"}
	out := new_ocean(m.width)
	if issue := build_satellite(set, paths[:], out, m);
	   issue != "" {delete(out.pixels); return {}, issue}
	if window != nil {retain_window(window, paths[:], &set, size)}
	return out, ""
}
