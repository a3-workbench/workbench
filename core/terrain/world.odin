// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:os"
import "core:strings"

// Keep positions at full precision. A shared scale encodes the nine basis
// components to within half a step of the largest component / 32767.
Instance :: struct {
	id:       u32,
	position: [3]f32,
	scale:    f32,
	basis:    [3][3]i16,
	model:    u16,
}
#assert(size_of(Instance) == 40)

pose :: proc(obj: ^Instance) -> [4][3]f32 {
	result: [4][3]f32
	for axis, i in obj.basis {
		for value, j in axis {result[i][j] = obj.scale * f32(value)}
	}
	result[3] = obj.position
	return result
}

Disk_Instance :: struct {
	id:        u32,
	model:     i32,
	transform: [4][3]f32, // Right, up, forward, translation. East, elevation, north.
}

World :: struct {
	models:  []string,
	objects: []Instance,
}

destroy_world :: proc(w: ^World) {
	for name in w.models {delete(name)}
	delete(w.models)
	delete(w.objects)
	w^ = {}
}

@(private)
take_world_name :: proc(data: ^[]u8) -> (string, bool) {
	n := strings.index_byte(string(data^[:min(len(data^), 1024)]), 0)
	if n < 0 {return "", false}
	s := string(data^[:n])
	data^ = data^[n + 1:]
	return s, true
}

@(private)
world_word :: proc(data: ^[]u8) -> int {
	if len(data^) < 4 {return -1}
	n := read_le(data^[:4])
	data^ = data^[4:]
	return n
}

// OPRW 25 follows the height map with texture filename/flag pairs, model
// paths, then class records containing two strings, a position and an ID.
@(private)
world_names :: proc(w: ^World, data: ^[]u8) -> string {
	materials := world_word(data)
	if materials < 0 || materials > 65536 {return "invalid material count"}
	for _ in 0 ..< materials * 2 {
		if _, ok := take_world_name(data); !ok {return "invalid material entry"}
	}
	count := world_word(data)
	if count < 0 || count > 65536 {return "invalid model count"}
	w.models = make([]string, count)
	for &model in w.models {
		name, ok := take_world_name(data)
		if !ok || name == "" {return "invalid model entry"}
		model = strings.clone(name)
	}
	classes := world_word(data)
	if classes < 0 || classes > 2000000 {return "invalid class count"}
	for _ in 0 ..< classes {
		for _ in 0 ..< 2 {
			if _, ok := take_world_name(data); !ok {return "invalid class entry"}
		}
		if len(data^) < 16 {return "invalid class position"}
		data^ = data^[16:]
	}
	return ""
}

@(private)
world_instances :: proc(w: ^World, data: []u8) -> string {
	if len(data) % 60 != 0 || len(data) / 60 > 3000000 {return "invalid object table length"}
	w.objects = make([]Instance, len(data) / 60)
	accepted := 0
	rows: for i in 0 ..< len(w.objects) {
		obj := &w.objects[accepted]
		// Each 60-byte record ends with four bytes of shape flags.
		row := data[i * 60:][:60]
		when ODIN_ENDIAN != .Little {#panic("OPRW transforms require little-endian targets")}
		#assert(size_of(Disk_Instance) == 56)
		record: Disk_Instance
		mem.copy(&record, raw_data(row), size_of(Disk_Instance))
		if record.model < 0 ||
		   int(record.model) >= len(w.models) {return "invalid object model index"}
		obj.id = record.id
		obj.model = u16(record.model)
		obj.position = record.transform[3]
		peak: f32
		for axis, j in record.transform {
			for v in axis {
				if !(abs(v) < 1e7) {
					// Reject the whole placement, never expose a non-finite matrix to culling.
					continue rows
				}
				if j < 3 {peak = max(peak, abs(v))}
			}
		}
		accepted += 1
		if peak < 1e-20 {continue}
		obj.scale = peak / 32767
		for axis, j in record.transform[:3] {
			for v, k in axis {obj.basis[j][k] = i16(math.round(v / obj.scale))}
		}
	}
	if accepted < len(w.objects) {
		if accepted == 0 {return "invalid world transform"}
		kept := make([]Instance, accepted)
		copy(kept, w.objects[:accepted])
		delete(w.objects)
		w.objects = kept
	}
	return ""
}

@(private)
world_parse :: proc(w: ^World, data: []u8) -> string {
	rest, side, materials := world_stream(data)
	if len(rest) == 0 {return "invalid OPRW terrain"}
	scratch := make([]u8, max(side * side * 4, materials * materials))
	defer delete(scratch)
	elevation := paa.unpack_stream(rest, scratch[:side * side * 4])
	if elevation == 0 {return "invalid elevation block"}
	rest = rest[elevation:]
	if err := world_names(w, &rest); err != "" {return err}
	if !skip_tree(&rest) {return "invalid object tree"}
	size := world_word(&rest)
	if size < 0 || !skip_tree(&rest) {return "invalid map tree"}
	info := world_word(&rest)
	if info < 0 || size + info > len(rest) {return "invalid map info size"}
	for length in ([2]int{materials * materials, side * side}) {
		n := paa.unpack_stream(rest, scratch[:length])
		if n == 0 {return "invalid world grid"}
		rest = rest[n:]
	}
	_ = world_word(&rest) // Maximum object ID.
	roads := world_word(&rest)
	if roads < 0 || roads + size + info != len(rest) {return "invalid road network size"}
	return world_instances(w, rest[roads:][:size])
}

// Read the installed Altis archive only. The returned world owns the model
// paths and instances, independent of the temporary WRP data.
load_objects :: proc(addons: string) -> (World, string) {
	return source_objects(fmt.tprintf("%s/map_altis.pbo", addons), "Altis.wrp")
}

source_objects :: proc(path, world: string) -> (World, string) {
	if world == "" {return {}, "loose terrain does not provide a scenery archive"}
	index, err := pbo.open_terrain(path)
	if err != "" {return {}, err}
	defer pbo.destroy(&index)
	file, open_err := os.open(path)
	if open_err != nil {return {}, "cannot open terrain archive"}
	defer os.close(file)
	for entry in index.entries {
		if !strings.equal_fold(entry.name, world) {continue}
		if entry.stored_size < 32 ||
		   entry.stored_size > 256 << 20 {return {}, "unsupported WRP record"}
		data: []u8
		if entry.compressed {
			reason: string
			data, reason = pbo.read_compressed(file, entry, 256 << 20)
			if reason != "" {return {}, reason}
		} else {
			data = make([]u8, int(entry.stored_size))
			n, read_err := os.read_full_at(file, data, entry.offset)
			if read_err != nil || n != len(data) {delete(data); return {}, "cannot read WRP"}
		}
		defer delete(data)
		w: World
		if reason := world_parse(&w, data); reason != "" {destroy_world(&w); return {}, reason}
		return w, ""
	}
	return {}, "WRP not found"
}
