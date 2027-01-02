// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:mem"
import "core:os"

HEIGHT_SIDE :: 4096
HEIGHT_COUNT :: HEIGHT_SIDE * HEIGHT_SIDE
HEIGHT_STEP :: 7.5
@(private)
Height_Grid :: struct {
	materials, side, cell_bits: int,
}
@(private)
altis_grid :: Height_Grid{1024, 4096, 0x41f00000}

// OPRW 25 stores three 16-way spatial trees before the compressed grids.
// A set bit denotes a child node, a clear bit a four-byte leaf.
@(private)
skip_node :: proc(data: []u8, depth: int) -> int {
	if depth > 8 || len(data) < 2 {return 0}
	mask := read_le(data[:2])
	at := 2
	for i in 0 ..< 16 {
		if at > len(data) {return 0}
		if mask & (1 << uint(i)) != 0 {
			size := skip_node(data[at:], depth + 1)
			if size == 0 {return 0}
			at += size
		} else {at += 4}
	}
	if at > len(data) {return 0}
	return at
}

@(private)
skip_tree :: proc(data: ^[]u8) -> bool {
	if len(data^) < 5 {return false}
	size := 4
	if data^[0] != 0 {size = skip_node(data^[1:], 0)}
	if size == 0 {return false}
	data^ = data^[1 + size:]
	return true
}

@(private)
height_stream :: proc(data: []u8, spec := altis_grid) -> []u8 {
	if len(data) < 32 ||
	   string(data[:4]) != "OPRW" ||
	   read_le(data[4:8]) != 25 ||
	   read_le(data[12:16]) != spec.materials ||
	   read_le(data[16:20]) != spec.materials ||
	   read_le(data[20:24]) != spec.side ||
	   read_le(data[24:28]) != spec.side ||
	   read_le(data[28:32]) != spec.cell_bits {return nil}
	return elevation_stream(data[32:], spec.side)
}

@(private)
elevation_stream :: proc(rest_bytes: []u8, side: int) -> []u8 {
	rest := rest_bytes
	if !skip_tree(&rest) || !skip_tree(&rest) || len(rest) < 4 {return nil}
	peaks := read_le(rest[:4])
	if peaks > (len(rest) - 4) / 12 {return nil}
	rest = rest[4 + 12 * peaks:]
	if !skip_tree(&rest) {return nil}
	scratch := make([]u8, side * side)
	defer delete(scratch)
	for _ in 0 ..< 2 { 	// grass and texture index
		size := paa.unpack_stream(rest, scratch)
		if size == 0 {return nil}
		rest = rest[size:]
	}
	return rest
}

@(private)
read_heights :: proc(file: ^os.File, entry: pbo.Entry, spec := altis_grid) -> ([]f32, string) {
	if entry.compressed || entry.stored_size < 32 {return nil, "unsupported WRP record"}
	// Cap memory regardless of archive size. The elevation stream is
	// contained in this prefix. No object or road data is needed.
	data := make([]u8, min(int(entry.stored_size), 64 << 20))
	defer delete(data)
	n, err := os.read_full_at(file, data, entry.offset)
	if n != len(data) || err != nil {return nil, "cannot read WRP"}
	stream := height_stream(data, spec)
	if len(stream) == 0 {return nil, "invalid OPRW terrain"}
	heights := make([]f32, spec.side * spec.side)
	when ODIN_ENDIAN != .Little {#panic("OPRW heights require a little-endian target")}
	if paa.unpack_stream(stream, mem.slice_to_bytes(heights)) == 0 {
		delete(heights)
		return nil, "invalid elevations"
	}
	for height in heights {
		if !(height >= -12000 && height <= 9000) {
			delete(heights)
			return nil, "invalid elevation value"
		}
	}
	return heights, ""
}

// Caller owns the samples. Heights run west to east, then south to north.
// Sample (x,y) is at (7.5*x,7.5*y) metres from the southwest corner.
load_heights :: proc(addons: string) -> ([]f32, string) {
	path := fmt.tprintf("%s/map_altis.pbo", addons)
	index, err := pbo.open(path)
	if err != "" {return nil, err}
	defer pbo.destroy(&index)
	file, open_err := os.open(path)
	if open_err != nil {return nil, "cannot open map_altis.pbo"}
	defer os.close(file)
	for entry in index.entries {
		if entry.name == "Altis.wrp" {return read_heights(file, entry)}
	}
	return nil, "Altis.wrp not found"
}

// Colour the seabed using the actual zero-metre coastline and water depth.
// Intended for a square north-up overview, never for an individual tile.
shade_water :: proc(image: paa.Image, heights: []f32, grid := HEIGHT_SIDE) {
	side := image.width
	if grid < 2 ||
	   grid > MAX_HEIGHT_SIDE ||
	   len(heights) != grid * grid ||
	   side != image.height ||
	   side <= 0 ||
	   side > WORLD_SIZE ||
	   len(image.pixels) != 4 * side * side {return}
	// Sample the same bilinear surface used by the editor at pixel centres.
	// Nearest-neighbour lookup shifts the coast by half a cell and can
	// discard the entire southern edge on a one-to-one grid.
	step := f64(grid) / f64(side)
	for y in 0 ..< side {
		v := min(f64(grid - 1), (f64(side - y) - 0.5) * step)
		row := min(grid - 2, int(v))
		fy := f32(v - f64(row))
		for x in 0 ..< side {
			u := min(f64(grid - 1), (f64(x) + 0.5) * step)
			column := min(grid - 2, int(u))
			fx := f32(u - f64(column))
			i := row * grid + column
			south := heights[i] * (1 - fx) + heights[i + 1] * fx
			north := heights[i + grid] * (1 - fx) + heights[i + grid + 1] * fx
			h := south * (1 - fy) + north * fy
			if !(h < 0) {continue}
			depth := int(min(-h * 2, 80))
			at := 4 * (y * side + x)
			image.pixels[at] = u8(53 - depth / 3)
			image.pixels[at + 1] = u8(127 - depth)
			image.pixels[at + 2] = u8(141 - depth)
			image.pixels[at + 3] = 255
		}
	}
}
