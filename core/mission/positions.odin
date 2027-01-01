// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strconv"
import "core:strings"

// Positions occur in source order, but map_entities emits a parent after its
// children. Record its span on reading the property and its index on closing
// the item. No sorting or entity IDs are needed.
Position_Span :: struct {
	start:  [3]int,
	size:   [3]u8, // number limits numeric tokens to 48 bytes.
	entity: int,
}

@(private)
POSITION_DOCUMENT_LIMIT :: 32 << 20

// Supply every position in map_entities order. The caller owns the returned
// string even if no coordinates changed.
with_positions :: proc(source: string, positions: [][3]f64) -> (string, Error) {
	if len(source) > POSITION_DOCUMENT_LIMIT {return "", .Unsupported}
	updated, err := splice_positions(source, positions)
	if err != .None {return "", err}
	// Reparse against the same read-only model, including entries lacking IDs.
	check, read_err := map_entities(updated)
	defer delete(check)
	if read_err != .None || len(check) != len(positions) {
		delete(updated)
		return "", .Invalid_Position
	}
	for entry, i in check {
		if entry.position != positions[i] {
			delete(updated)
			return "", .Invalid_Position
		}
	}
	return updated, .None
}

@(private)
splice_positions :: proc(source: string, positions: [][3]f64) -> (string, Error) {
	spans: [dynamic]Position_Span
	entities: [dynamic]Entity
	defer delete(spans)
	defer delete(entities)
	_, err := parse(source, -1, &entities, &spans)
	if err != .None {return "", err}
	if len(entities) != len(positions) ||
	   len(spans) != len(positions) {return "", .Invalid_Position}

	builder := strings.builder_make(0, len(source))
	success := false
	defer if !success {strings.builder_destroy(&builder)}
	buffer: [64]u8
	cursor, written := 0, 0
	for span in spans {
		for v, i in positions[span.entity] {
			if v == entities[span.entity].position[i] {continue}
			if !(v >= -3.4e38 && v <= 3.4e38) {return "", .Invalid_Position}
			text, ok := strconv.write_float(buffer[:], v, 'g', -1, 64, {})
			if !ok {return "", .Invalid_Position}
			start := span.start[i]
			written += start - cursor + len(text)
			if written > POSITION_DOCUMENT_LIMIT {return "", .Unsupported}
			strings.write_string(&builder, source[cursor:start])
			strings.write_string(&builder, text)
			cursor = start + int(span.size[i])
		}
	}
	written += len(source) - cursor
	if written > POSITION_DOCUMENT_LIMIT {return "", .Unsupported}
	strings.write_string(&builder, source[cursor:])
	result := strings.to_string(builder)
	if len(result) != written {return "", .Unsupported}
	success = true
	return result, .None
}
