// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:mem"
import "core:os"
import "core:strings"

MAX_HEIGHT_SIDE :: 8192
Heightmap :: struct {
	samples: []f32,
	side:    int,
	size:    f64,
}

// WRP 25 inserted an application ID after the version. Editable 8WVR
// starts directly with the texture grid and stores raw float heights.
@(private)
height_header :: proc(header: []u8) -> (grid: Heightmap, start: int, raw: bool) {
	if len(header) < 24 {return}
	offset := 4
	switch string(header[:4]) {
	case "8WVR":
		raw = true
	case "OPRW":
		switch read_le(header[4:8]) {
		case 24:
			offset = 8
		case 25:
			offset = 12
		case:
			return
		}
	case:
		return
	}
	if len(header) < offset + 20 {return}
	data := header[offset:]
	cells := read_le(data[:4])
	side := read_le(data[8:12])
	bits := u32(read_le(data[16:20]))
	cell := transmute(f32)bits
	size := f64(cell) * f64(cells)
	if cells < 1 ||
	   cells > MAX_HEIGHT_SIDE ||
	   side < 2 ||
	   side > MAX_HEIGHT_SIDE ||
	   cells != read_le(data[4:8]) ||
	   side != read_le(data[12:16]) ||
	   !(size >= 1 && size <= 1e6) {return}
	return Heightmap{side = side, size = size}, offset + 20, raw
}

@(private)
read_heightmap :: proc(
	file: ^os.File,
	offset, length: i64,
	buffer: []u8 = nil,
) -> (
	Heightmap,
	string,
) {
	if length < 24 {return {}, "truncated terrain header"}
	header: [32]u8
	used := min(int(length), len(header))
	if !height_read(file, header[:used], offset, buffer) {return {}, "cannot read terrain header"}
	grid, start, raw := height_header(header[:used])
	if start ==
	   0 {return {}, "expected square OPRW 24, 25 or 8WVR terrain up to 8192 samples per side"}
	count := grid.side * grid.side
	remaining := int(length) - start
	when ODIN_ENDIAN != .Little {#panic("WRP heights require a little-endian target")}
	if raw {
		if remaining < count * 4 {return {}, "truncated 8WVR heights"}
		grid.samples = make([]f32, count)
		if !height_read(
			file,
			mem.slice_to_bytes(grid.samples),
			offset + i64(start),
			buffer,
		) {delete(grid.samples); return {}, "cannot read 8WVR heights"}
	} else {
		// Bound reads even when object data occupies most of a large WRP.
		if remaining < 19 {return {}, "truncated OPRW terrain"}
		data := buffer
		if buffer != nil {
			data = buffer[start:]
		} else {
			data = make([]u8, min(remaining, max(64 << 20, count * 4)))
		}
		defer if buffer == nil {delete(data)}
		if buffer == nil &&
		   !height_read(
				   file,
				   data,
				   offset + i64(start),
				   nil,
			   ) {return {}, "cannot read OPRW terrain"}
		stream := elevation_stream(data, grid.side)
		if len(stream) == 0 {return {}, "invalid terrain grids"}
		grid.samples = make([]f32, count)
		if paa.unpack_stream(stream, mem.slice_to_bytes(grid.samples)) == 0 {
			delete(grid.samples)
			return {}, "invalid compressed terrain heights"
		}
	}
	for value in grid.samples {
		if !(value >= -12000 &&
			   value <= 9000) {delete(grid.samples); return {}, "invalid height sample"}
	}
	return grid, ""
}

// Pass an empty entry for a loose WRP. Samples run west to east, then
// south to north. The caller owns samples. Size is the extent in metres.
load_heightmap :: proc(path, entry: string) -> (Heightmap, string) {
	if !os.is_file(path) {return {}, "expected a regular terrain file"}
	file, err := os.open(path)
	if err != nil {return {}, "cannot open terrain"}
	defer os.close(file)
	if entry == "" {
		size, problem := os.file_size(file)
		if problem != nil {return {}, "cannot measure terrain file"}
		return read_heightmap(file, 0, size)
	}
	index, reason := pbo.open_terrain(path)
	if reason != "" {return {}, reason}
	defer pbo.destroy(&index)
	for item in index.entries {
		if !strings.equal_fold(item.name, entry) {continue}
		if item.compressed {
			data, problem := pbo.read_compressed(file, item, 256 << 20)
			if problem != "" {return {}, problem}
			defer delete(data)
			return read_heightmap(file, 0, i64(len(data)), data)
		}
		return read_heightmap(file, item.offset, i64(item.stored_size))
	}
	return {}, "world missing from archive"
}

// Return the compressed elevation stream and dimensions for scenery parsing.
@(private)
world_stream :: proc(data: []u8) -> (stream: []u8, side: int, materials: int) {
	grid, start, raw := height_header(data)
	if raw || start == 0 {return}
	stream = elevation_stream(data[start:], grid.side)
	if len(stream) == 0 {return}
	return stream, grid.side, read_le(data[start - 20:start - 16])
}

@(private)
height_read :: proc(file: ^os.File, dst: []u8, offset: i64, buffer: []u8) -> bool {
	if buffer != nil {
		if offset < 0 || offset > i64(len(buffer)) {return false}
		return copy(dst, buffer[int(offset):]) == len(dst)
	}
	n, err := os.read_full_at(file, dst, offset)
	return err == nil && n == len(dst)
}
