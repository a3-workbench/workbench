// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:os"
import "core:strings"

Surface_Window :: struct {
	path, entry:              string,
	size, cell, scale, inset: f64,
	paths:                    [dynamic]string,
	records:                  [dynamic]Surface_Record,
	key:                      [2]int,
	tiles:                    [4]Surface_Tile,
	valid:                    bool,
}

Surface_Tile :: struct {
	mask:     paa.Image,
	names:    [5]string,
	textures: [5]string,
}

Surface_Record :: struct {
	x, y, file, slots: int,
	entry:             pbo.Entry,
}

destroy_surfaces :: proc(w: ^Surface_Window) {
	for path in w.paths {delete(path)}
	delete(w.paths)
	delete(w.records)
	delete(w.path)
	delete(w.entry)
	for &tile in w.tiles {free_surface_tile(&tile)}
	w^ = {}
}

@(private)
free_surface_tile :: proc(t: ^Surface_Tile) {
	for name in t.names {delete(name)}
	for path in t.textures {delete(path)}
	delete(t.mask.pixels)
	t^ = {}
}

// Only read masks and materials in the world PBO or its own layer archives.
// Material references never become file-system paths.
@(private)
index_surfaces :: proc(w: ^Surface_Window) -> bool {
	if w.entry == "" || !strings.equal_fold(os.ext(w.path), ".pbo") {return false}
	dir := os.dir(w.path)
	files, err := os.read_directory_by_path(dir, 8192, context.allocator)
	defer os.file_info_slice_delete(files, context.allocator)
	if err != nil && err != .EOF {return false}
	stem := strings.to_lower(os.base(w.path[:len(w.path) - 4]))
	defer delete(stem)
	alternate := strings.trim_suffix(stem, "_terrain")
	append(&w.paths, strings.clone(w.path))
	for file in files {
		if file.type != .Regular {continue}
		name := strings.to_lower(file.name)
		defer delete(name)
		if !satellite_sibling(stem, name) && !satellite_sibling(alternate, name) {continue}
		if len(w.paths) >= 20 {return false}
		append(&w.paths, fmt.aprintf("%s/%s", dir, file.name))
	}
	for path, i in w.paths {
		if !surface_archive(w, path, i) {return false}
	}
	return w.cell >= 80 && w.cell <= w.size * 2
}

@(private)
surface_archive :: proc(w: ^Surface_Window, path: string, id: int) -> bool {
	index, problem := pbo.open_terrain(path)
	if problem != "" {return false}
	defer pbo.destroy(&index)
	found := false
	transforms := 0
	for entry in index.entries {
		if id == 0 && strings.equal_fold(entry.name, w.entry) {found = true}
		leaf := satellite_leaf(entry.name)
		if len(leaf) < 16 || len(leaf) > 96 || leaf[1] != '_' {continue}
		x, y, slots := surface_leaf(leaf)
		if slots < 0 {continue}
		if len(w.records) >= 65536 {return false}
		ref := entry
		ref.name = ""
		append(&w.records, Surface_Record{x, y, id, slots, ref})
		if slots == 0 || w.cell > 0 || transforms >= 8 {continue}
		transforms += 1
		data := surface_bytes(path, entry, 65536)
		defer delete(data)
		uv := satellite_transform(data)
		if !(uv.scale > 0 && uv.scale <= 1) {continue}
		inset := (uv.inset + f64(x)) / (1 + 2 * f64(x))
		if !(inset >= -0.0001 && inset <= 0.25) {continue}
		expected := w.size * uv.scale + inset - f64(y) * (1 - 2 * inset)
		if !(abs(uv.north - expected) < 0.001) {continue}
		w.inset = max(0, inset)
		w.scale = uv.scale
		w.cell = (1 - 2 * w.inset) / w.scale
	}
	return id != 0 || found
}

// A terrain material may omit unused slots. Preserve the positions of all
// remaining layers when combining the cell variants of a single mask.
@(private)
surface_leaf :: proc(name: string) -> (int, int, int) {
	if len(name) < 16 || name[1] != '_' || name[9] != '_' {return 0, 0, -1}
	for i in ([6]int{2, 3, 4, 6, 7, 8}) {
		if name[i] < '0' || name[i] > '9' {return 0, 0, -1}
	}
	x := 100 * int(name[2] - '0') + 10 * int(name[3] - '0') + int(name[4] - '0')
	y := 100 * int(name[6] - '0') + 10 * int(name[7] - '0') + int(name[8] - '0')
	if (name[0] == 'm' || name[0] == 'M') &&
	   name[5] == '_' &&
	   strings.equal_fold(name[10:], "lca.paa") {return x, y, 0}
	if (name[0] != 'p' && name[0] != 'P') ||
	   name[5] != '-' ||
	   !strings.equal_fold(name[len(name) - 6:], ".rvmat") {return 0, 0, -1}
	tokens := name[10:len(name) - 6]
	slots := 0
	for i in 0 ..< 5 {
		token, rest, more := surface_split(tokens, "_")
		if len(token) > 1 && (token[0] == 'l' || token[0] == 'L') {
			slots |= 1 << uint(i)
		} else if token != "n" && token != "N" {return 0, 0, -1}
		if !more {return x, y, slots if slots != 0 else -1}
		tokens = rest
	}
	return 0, 0, -1
}

@(private)
surface_bytes :: proc(path: string, entry: pbo.Entry, limit: int) -> []u8 {
	if entry.stored_size == 0 || int(entry.stored_size) > limit {return nil}
	file, err := os.open(path)
	if err != nil {return nil}
	defer os.close(file)
	if entry.compressed {
		data, _ := pbo.read_compressed(file, entry, limit)
		return data
	}
	data := make([]u8, int(entry.stored_size))
	n, problem := os.read_full_at(file, data, entry.offset)
	if n != len(data) || problem != nil {delete(data); return nil}
	return data
}

@(private)
surface_names :: proc(tile: ^Surface_Tile, data: []u8, mask: int) {
	slots := mask
	s := string(data)
	if !strings.has_prefix(s, "\x00raP") {return}
	for slots != 0 {
		_, rest, ok := surface_split(s, "texture\x00")
		if !ok {return}
		path, tail, terminated := surface_split(rest, "\x00")
		if !terminated {return}
		s = tail
		leaf := satellite_leaf(path)
		if len(leaf) <= 7 ||
		   len(leaf) > 128 ||
		   !strings.equal_fold(leaf[len(leaf) - 7:], "_co.paa") {continue}
		for &name, i in tile.names {
			bit := 1 << uint(i)
			if slots & bit == 0 {continue}
			if name == "" && len(path) <= 512 {
				name = strings.to_lower(leaf[:len(leaf) - 4])
				tile.textures[i] = strings.clone(path)
			}
			slots &~= bit
			break
		}
	}
}

prepare_surfaces :: proc(
	w: ^Surface_Window,
	path, entry: string,
	size: f64,
	center: [2]f64,
) -> bool {
	if !(size > 0 && size <= 1e6) {return false}
	if w.path != path || w.entry != entry || w.size != size {
		destroy_surfaces(w)
		w.path = strings.clone(path)
		w.entry = strings.clone(entry)
		w.size = size
		w.key = {-2, -2}
		if !index_surfaces(w) {w.cell = 0; return false}
	}
	if w.cell <= 0 {return false}
	for axis in center {if !(axis >= 0 && axis <= size) {return false}}
	key := [2]int{int(center.x / w.cell + 0.5) - 1, int((size - center.y) / w.cell + 0.5) - 1}
	if key == w.key {return w.valid}
	w.key = key
	w.valid = false
	for &tile in w.tiles {free_surface_tile(&tile)}
	budget := 128
	for rec in w.records {
		x, y := rec.x - key.x, rec.y - key.y
		if x < 0 || x > 1 || y < 0 || y > 1 {continue}
		if budget == 0 {break}
		tile := &w.tiles[y * 2 + x]
		if rec.slots == 0 && len(tile.mask.pixels) != 0 {continue}
		budget -= 1
		data := surface_bytes(w.paths[rec.file], rec.entry, 65536 if rec.slots != 0 else 2 << 20)
		defer delete(data)
		if rec.slots != 0 {
			surface_names(tile, data, rec.slots)
		} else {
			img, problem := paa.decode(data)
			if problem != .None {continue}
			if img.width != img.height || img.width > 1024 {delete(img.pixels); continue}
			normalise_surface_alpha(img)
			tile.mask = img
			w.valid = true
		}
	}
	return w.valid
}

// Terrain Builder LCA masks on Altis reserve mid-alpha for the four RGB
// materials and full alpha for the extra material. Legacy masks with zero
// alpha already use the inverse opacity expected by both terrain renderers.
// Convert before filtering so an edge between two layers blends correctly.
@(private)
normalise_surface_alpha :: proc(img: paa.Image) {
	mid := 0
	for i := 3; i < len(img.pixels); i += 4 {
		a := img.pixels[i]
		if a < 125 {return}
		if a >= 127 && a <= 129 {mid += 1}
	}
	if mid == 0 {return}
	for i := 3; i < len(img.pixels); i += 4 {
		img.pixels[i] = u8(min(255, (255 - int(img.pixels[i])) * 255 / 127))
	}
}

// North-up tile UVs include the terrain mask's gutter.
surface_uv :: proc(w: ^Surface_Window, pos: [2]f64) -> (int, [2]f64) {
	if !w.valid {return -1, {}}
	local := [2]f64{pos.x, w.size - pos.y}
	indices: [2]int
	for v, i in local {
		if !(v >= 0 && v < w.size) {return -1, {}}
		id := int(v / w.cell)
		indices[i] = id - w.key[i]
		if indices[i] < 0 || indices[i] > 1 {return -1, {}}
		local[i] = (v - f64(id) * w.cell) * w.scale + w.inset
	}
	return indices.y * 2 + indices.x, local
}

// Borrowed diffuse texture stem, valid until the next window change.
surface_at :: proc(w: ^Surface_Window, pos: [2]f64) -> string {
	id, local := surface_uv(w, pos)
	if id < 0 {return ""}
	tile := &w.tiles[id]
	side := tile.mask.width
	if side == 0 {return ""}
	x := clamp(int(local.x * f64(side)), 0, side - 1)
	y := clamp(int(local.y * f64(side)), 0, side - 1)
	start := 4 * (y * side + x)
	p := tile.mask.pixels[start:start + 4]
	// The fifth layer uses inverse alpha. Its transparent texels can
	// still carry the neighbouring layer's RGB in the DXT block.
	r, g, b, a := int(p[0]), int(p[1]), int(p[2]), int(p[3])
	weights := [5]int{(255 - r - g - b) * a, r * a, g * a, b * a, (255 - a) * 255}
	best := 0
	for v, i in weights {if v > weights[best] {best = i}}
	return tile.names[best]
}

@(private)
surface_split :: proc(s, delim: string) -> (string, string, bool) {
	i := strings.index(s, delim)
	if i < 0 {return s, "", false}
	return s[:i], s[i + len(delim):], true
}
