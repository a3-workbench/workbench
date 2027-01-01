// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"
import "core:os"
import "core:strings"

Error :: enum {
	None,
	Invalid_Source,
	Metadata_Mismatch,
	Invalid_Position,
	Encode_Failed,
	Invalid_Path,
	Exists,
	Write_Failed,
}

is_binary :: proc(source: string) -> bool {
	return strings.has_prefix(source, "\x00raP")
}

// The caller owns the returned array. Keep source alive for the borrowed strings.
read :: proc(source: string) -> ([dynamic]mission.Entity, Error) {
	if !is_binary(source) {
		items, err := mission.map_entities(source)
		if err != .None {return nil, .Invalid_Source}
		return items, .None
	}
	binary, err := rap.map_entities(source)
	if err != .None {return nil, .Invalid_Source}
	defer delete(binary)
	items := make([dynamic]mission.Entity, len(binary))
	for entity, i in binary {
		items[i] = mission.Entity {
			id          = entity.id,
			kind        = entity.kind,
			object_type = entity.object_type,
			position    = entity.position,
		}
	}
	return items, .None
}

same_entity :: proc(first, second: mission.Entity) -> bool {
	return(
		first.id == second.id &&
		first.kind == second.kind &&
		first.object_type == second.object_type \
	)
}

check_edit :: proc(source: string, points: []mission.Entity) -> Error {
	original, err := read(source)
	if err != .None {return err}
	defer delete(original)
	if len(points) != len(original) {return .Metadata_Mismatch}
	for point, i in points {
		if !same_entity(point, original[i]) {return .Metadata_Mismatch}
		for v in point.position {
			// The positive test rejects NaN as well as infinity.
			if !(v >= -3.4e38 && v <= 3.4e38) {return .Invalid_Position}
		}
	}
	return .None
}

// Confirm the edited source is still readable before opening a destination.
// A binary coordinate may be rounded to single precision by the raP writer.
matches :: proc(encoded: string, points: []mission.Entity) -> bool {
	entries, err := read(encoded)
	if err != .None {return false}
	defer delete(entries)
	if len(entries) != len(points) {return false}
	binary := is_binary(encoded)
	for entity, i in entries {
		if !same_entity(entity, points[i]) {return false}
		for value, axis in entity.position {
			expected := points[i].position[axis]
			if value == expected {continue}
			if !binary || value != f64(f32(expected)) {return false}
		}
	}
	return true
}

// The caller owns the result, even for a byte-identical edit.
serialize :: proc(source: string, points: []mission.Entity) -> (string, Error) {
	if err := check_edit(source, points); err != .None {return "", err}
	positions := make([][3]f64, len(points))
	defer delete(positions)
	for item, i in points {positions[i] = item.position}
	encoded: string
	if is_binary(source) {
		result, err := rap.with_positions(source, positions)
		if err != .None {return "", .Encode_Failed}
		encoded = result
	} else {
		result, err := mission.with_positions(source, positions)
		if err != .None {return "", .Encode_Failed}
		encoded = result
	}
	if !matches(encoded, points) {
		delete(encoded)
		return "", .Encode_Failed
	}
	return encoded, .None
}

// Use exclusive creation to protect the original mission and any existing copy.
export_copy :: proc(path, source: string, points: []mission.Entity) -> Error {
	if len(path) < 5 ||
	   strings.index_byte(path, 0) >= 0 ||
	   !strings.equal_fold(path[len(path) - 4:], ".sqm") {
		return .Invalid_Path
	}
	encoded, status := serialize(source, points)
	if status != .None {return status}
	defer delete(encoded)
	file, err := os.open(path, {.Write, .Create, .Excl})
	if err == .Exist {return .Exists}
	if err != nil {return .Write_Failed}
	n, write_err := os.write(file, transmute([]u8)encoded)
	close_err := os.close(file)
	if write_err != nil || close_err != nil || n != len(encoded) {
		_ = os.remove(path)
		return .Write_Failed
	}
	return .None
}
