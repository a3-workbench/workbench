// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:os"

WORLD_SIZE :: 30720
GRID :: 64
CELL :: WORLD_SIZE / GRID
// Altis materials use 1/512 UV scale with a 1/32 offset on both axes.
GUTTER :: 16
TILE_SIZE :: CELL + 2 * GUTTER

QUADRANTS :: [4]string {
	"map_altis_data_layers_00_00.pbo",
	"map_altis_data_layers_01_00.pbo",
	"map_altis_data_layers_00_01.pbo",
	"map_altis_data_layers_01_01.pbo",
}

@(private)
tile_name :: proc(name: string) -> (x, y: int, ok: bool) {
	if len(name) != len("s_000_000_lco.paa") ||
	   name[:3] != "s_0" ||
	   name[5:7] != "_0" ||
	   name[9:] != "_lco.paa" {return}
	for i in ([]int{3, 4, 7, 8}) {
		if name[i] < '0' || name[i] > '9' {return}
	}
	x = 10 * int(name[3] - '0') + int(name[4] - '0')
	y = 10 * int(name[7] - '0') + int(name[8] - '0')
	ok = x < GRID && y < GRID
	return
}

@(private)
read_le :: proc(data: []u8) -> int {
	result: int
	for byte, i in data {result |= int(byte) << uint(i * 8)}
	return result
}

// Read just the requested mip level from Altis' DXT1 satellite tiles.
// The SFFO offsets and byte count must stay inside the same PBO record.
@(private)
read_mip :: proc(
	file: ^os.File,
	entry: pbo.Entry,
	lod: int,
	tile_size := TILE_SIZE,
) -> (
	paa.Image,
	string,
) {
	header: [116]u8
	if entry.compressed ||
	   int(entry.stored_size) < len(header) {return {}, "invalid satellite record"}
	n, err := os.read_full_at(file, header[:], entry.offset)
	if err != nil || n != len(header) {return {}, "cannot read satellite header"}
	if read_le(header[:2]) != 0xff01 ||
	   string(header[34:42]) != "GGATSFFO" ||
	   read_le(header[42:46]) != 64 ||
	   read_le(header[46:50]) != 112 {
		return {}, "unsupported satellite header"
	}
	level := lod
	side := tile_size >> uint(lod)
	if read_le(header[112:114]) == 4 && read_le(header[114:]) == 4 {
		// Some uniform tiles contain only a single 4x4 block.
		level = 0
		side = 4
	}
	table := 46 + 4 * level
	offset := read_le(header[table:table + 4])
	if offset < 112 || offset + 7 > int(entry.stored_size) {return {}, "missing satellite mip"}
	meta: [7]u8
	n, err = os.read_full_at(file, meta[:], entry.offset + i64(offset))
	if err != nil || n != len(meta) {return {}, "cannot read satellite mip"}
	length := read_le(meta[4:])
	if (read_le(meta[:2]) & 0x7fff) != side ||
	   read_le(meta[2:4]) != side ||
	   length > side * side ||
	   offset + 7 + length > int(entry.stored_size) {
		return {}, "invalid satellite mip"
	}
	// Adapt a single mip to the existing PAA decoder, with no tags or palette.
	data := make([]u8, 11 + length)
	defer delete(data)
	data[0], data[1] = header[0], header[1]
	copy(data[4:], meta[:])
	n, err = os.read_full_at(file, data[11:], entry.offset + i64(offset + 7))
	if err != nil || n != length {return {}, "cannot read satellite texture"}
	image, decode_err := paa.decode(data)
	if decode_err != .None {return {}, "cannot decode satellite texture"}
	return image, ""
}

@(private)
blit :: proc(out, tile: paa.Image, x, y, lod: int, cell := CELL) {
	size := cell >> uint(lod)
	pad := GUTTER >> uint(lod)
	for row in 0 ..< size {
		dst := ((y * size + row) * out.width + x * size) * 4
		if tile.width == 4 {
			for col in 0 ..< size {
				src := ((row % 4) * 4 + col % 4) * 4
				copy(out.pixels[dst + col * 4:][:4], tile.pixels[src:src + 4])
			}
		} else {
			src := ((row + pad) * tile.width + pad) * 4
			copy(out.pixels[dst:dst + size * 4], tile.pixels[src:src + size * 4])
		}
	}
}

@(private)
read_archive :: proc(
	path: string,
	out: paa.Image,
	lod: int,
	only_x, only_y: int,
	cell := CELL,
	grid := GRID,
) -> (
	int,
	string,
) {
	index, err := pbo.open(path)
	if err != "" {return 0, err}
	defer pbo.destroy(&index)
	file, open_err := os.open(path)
	if open_err != nil {return 0, "cannot open satellite archive"}
	defer os.close(file)
	count := 0
	seen: [GRID][GRID]bool
	for entry in index.entries {
		x, y, ok := tile_name(entry.name)
		if !ok {continue}
		if x >= grid || y >= grid {return 0, "satellite tile outside world"}
		if seen[y][x] {return 0, "duplicate satellite tile"}
		seen[y][x] = true
		if only_x >= 0 {
			if x != only_x || y != only_y {continue}
			x, y = 0, 0
		}
		image, reason := read_mip(file, entry, lod, cell + 2 * GUTTER)
		if reason != "" {return 0, reason}
		blit(out, image, x, y, lod, cell)
		delete(image.pixels)
		count += 1
	}
	return count, ""
}

@(private)
new_ocean :: proc(side: int) -> paa.Image {
	pixels := make([]u8, side * side * 4)
	// Shared seabed colour where the game uses tiled_s_co instead of imagery.
	pixels[0], pixels[1], pixels[2], pixels[3] = 77, 73, 71, 255
	for n := 4; n < len(pixels); n *= 2 {copy(pixels[n:], pixels[:n])}
	return {side, side, pixels}
}

// North-up RGBA overview of [0,30720] metres on both axes. Caller owns pixels.
load_altis :: proc(addons: string, lod: int = 3) -> (paa.Image, string) {
	if lod < 2 || lod > 4 {return {}, "expected satellite mip level 2, 3 or 4"}
	out := new_ocean(WORLD_SIZE >> uint(lod))
	for name in QUADRANTS {
		n, err := read_archive(fmt.tprintf("%s/%s", addons, name), out, lod, -1, -1)
		if err != "" || n == 0 {
			delete(out.pixels)
			if err != "" {return {}, err}
			return {}, "empty satellite archive"
		}
	}
	return out, ""
}

// Full-detail 480m square, indexed from the northwest. Caller owns pixels.
load_tile :: proc(addons: string, x, y: int) -> (paa.Image, string) {
	if x < 0 || y < 0 || x >= GRID || y >= GRID {return {}, "tile outside Altis"}
	paths := QUADRANTS
	name := paths[(y / 32) * 2 + x / 32]
	out := new_ocean(CELL)
	_, err := read_archive(fmt.tprintf("%s/%s", addons, name), out, 0, x, y)
	if err != "" {delete(out.pixels); return {}, err}
	return out, ""
}
