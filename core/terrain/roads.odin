// SPDX-License-Identifier: MPL-2.0
package terrain

import "../pbo"
import le "core:encoding/endian"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strconv"
import "core:strings"

Road_Type :: struct {
	width:   f64,
	texture: string,
}
Road_Link :: struct {
	a, b:          [2]f64,
	start, length: f64,
	kind:          int,
}
Roads :: struct {
	types: [64]Road_Type,
	links: [dynamic]Road_Link,
}

destroy_roads :: proc(r: ^Roads) {
	for t in r.types {delete(t.texture)}
	delete(r.links)
	r^ = {}
}

@(private)
road_styles :: proc(r: ^Roads, cfg: string) {
	// Read only literal road declarations. The config never selects a host file.
	kind := 0
	for raw in strings.split(cfg, "\n", context.temp_allocator) {
		line := strings.trim_space(raw)
		if len(line) > 10 && strings.equal_fold(line[:10], "class Road") {
			digits, _, _ := surface_split(line[10:], "{")
			id, ok := strconv.parse_int(strings.trim_space(digits), 10)
			kind = id if ok && id > 0 && id < len(r.types) else 0
			continue
		}
		if kind == 0 {continue}
		if strings.has_prefix(line, "}") {kind = 0; continue}
		name, value, ok := surface_split(line, "=")
		if !ok {continue}
		name = strings.trim_space(name)
		value = strings.trim_space(value)
		if strings.equal_fold(name, "width") {
			value, _, _ = surface_split(value, ";")
			width, valid := strconv.parse_f64(strings.trim_space(value))
			if valid && width >= 1 && width <= 64 {r.types[kind].width = width}
		} else if strings.equal_fold(name, "mainStrTex") && strings.has_prefix(value, "\"") {
			texture, _, valid := surface_split(value[1:], "\"")
			if valid &&
			   len(texture) <= 512 &&
			   r.types[kind].texture == "" {r.types[kind].texture = strings.clone(texture)}
		}
	}
}

@(private)
road_field :: proc(db: []u8) -> (rows: []u8, stride, offset, width: int) {
	if len(db) < 33 {return}
	header := int(le.unchecked_get_u16le(db[8:]))
	stride = int(le.unchecked_get_u16le(db[10:]))
	if header < 33 || header > len(db) || stride == 0 {return}
	offset = 1
	for i := 32; i + 32 <= header; i += 32 {
		size := int(db[i + 16])
		if offset + size > stride {return}
		if strings.equal_fold(string(db[i:i + 3]), "ID\x00") && size > 0 {
			return db[header:], stride, offset, size
		}
		offset += size
	}
	return
}

@(private)
road_point :: proc(b: []u8) -> [2]f64 {
	return {transmute(f64)le.unchecked_get_u64le(b), transmute(f64)le.unchecked_get_u64le(b[8:])}
}

@(private)
road_parts :: proc(r: ^Roads, body: []u8, kind: int, easting: f64) -> bool {
	if len(body) < 4 {return false}
	shape := pbo.little_u32(body)
	if shape == 0 {return true}
	if (shape != 3 && shape != 13 && shape != 23) || len(body) < 44 {return false}
	parts := int(pbo.little_u32(body[36:]))
	count := int(pbo.little_u32(body[40:]))
	base := 44 + 4 * parts
	if parts < 1 ||
	   parts > count ||
	   base + count * 16 > len(body) ||
	   pbo.little_u32(body[44:]) != 0 {return false}
	for i in 0 ..< parts {
		first := int(pbo.little_u32(body[44 + i * 4:]))
		end := count if i + 1 == parts else int(pbo.little_u32(body[48 + i * 4:]))
		if end <= first || end > count {return false}
		a: [2]f64
		start: f64
		for j in first ..< end {
			b := road_point(body[base + 16 * j:])
			b.x -= easting
			if !(abs(b.x) <= 1e6 && abs(b.y) <= 1e6) {return false}
			if j != first {
				d := b - a
				length := math.sqrt(d.x * d.x + d.y * d.y)
				if length > 0.001 {
					if len(r.links) >= 300000 {return false}
					append(&r.links, Road_Link{a, b, start, length, kind})
					start += length
				}
			}
			a = b
		}
	}
	return true
}

@(private)
road_shapes :: proc(r: ^Roads, shp, db: []u8) -> bool {
	rows, stride, offset, width := road_field(db)
	if len(rows) == 0 ||
	   len(shp) < 100 ||
	   le.unchecked_get_u32be(shp) != 9994 ||
	   int(le.unchecked_get_u32be(shp[24:])) * 2 != len(shp) {return false}
	// Terrain Builder projects the island with a 200 km false easting.
	base := f64(200000) if road_point(shp[36:]).x >= 190000 else f64(0)
	data := shp[100:]
	for len(data) > 0 {
		if len(data) < 8 || len(rows) < stride {return false}
		length := int(le.unchecked_get_u32be(data[4:])) * 2
		if length < 4 || length > len(data) - 8 {return false}
		kind, ok := strconv.parse_int(strings.trim_space(string(rows[offset:][:width])), 10)
		if rows[0] != '*' && ok && kind > 0 && kind < len(r.types) && r.types[kind].width > 0 {
			if !road_parts(r, data[8:][:length], kind, base) {return false}
		}
		data = data[8 + length:]
		rows = rows[stride:]
	}
	return len(r.links) > 0
}

@(private)
road_archive :: proc(path: string) -> Roads {
	idx, problem := pbo.open_terrain(path)
	if problem != "" {return {}}
	defer pbo.destroy(&idx)
	shp, db, cfg: pbo.Entry
	for entry in idx.entries {
		name := entry.name
		for i := len(name) - 1;
		    i >= 0;
		    i -= 1 {if name[i] == '/' || name[i] == '\\' {name = name[i + 1:]; break}}
		if strings.equal_fold(name, "roads.shp") {shp = entry}
		if strings.equal_fold(name, "roads.dbf") {db = entry}
		if strings.equal_fold(name, "RoadsLib.cfg") {cfg = entry}
	}
	if shp.stored_size == 0 || db.stored_size == 0 || cfg.stored_size == 0 {return {}}
	styles := surface_bytes(path, cfg, 64 << 10)
	defer delete(styles)
	data := surface_bytes(path, shp, 16 << 20)
	defer delete(data)
	rows := surface_bytes(path, db, 8 << 20)
	defer delete(rows)
	r: Roads
	road_styles(&r, string(styles))
	if !road_shapes(&r, data, rows) {destroy_roads(&r)}
	return r
}

load_roads :: proc(path: string) -> Roads {
	if !strings.equal_fold(os.ext(path), ".pbo") {return {}}
	r := road_archive(path)
	if len(r.links) > 0 {return r}
	stem := path[:len(path) - 4]
	return road_archive(fmt.tprintf("%s_data.pbo", stem))
}
