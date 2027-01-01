// SPDX-License-Identifier: MPL-2.0
package rap

Edit :: struct {
	bytes:     []u8,
	positions: [][3]f64,
	next:      int,
}

// Return an owned copy. The caller supplies one position per map_entities
// result from this exact source, including unchanged items. IDs are not keys.
with_positions :: proc(source: string, positions: [][3]f64) -> (string, Error) {
	if len(source) > 64 * 1024 * 1024 || len(positions) > 100_000 {return "", .Limit}
	data := make([]u8, len(source))
	copy(data, source)
	edit := Edit {
		bytes     = data,
		positions = positions,
	}
	_, err := parse(source, nil, &edit)
	if err == .None && edit.next != len(positions) {err = .Malformed}
	if err == .None {
		// Validate the edited bytes independently before transferring ownership.
		check, read_err := map_entities(string(data))
		defer delete(check)
		err = read_err
		if err == .None && len(check) != len(positions) {err = .Malformed}
	}
	if err != .None {
		delete(data)
		return "", err
	}
	return string(data), .None
}

// Called at item completion, in the same order used to append map entities.
// Each coordinate has a one-byte type and four-byte little-endian payload.
patch_position :: proc(edit: ^Edit, item: Item) -> Error {
	if edit.next >= len(edit.positions) {return .Malformed}
	position := edit.positions[edit.next]
	edit.next += 1
	for value, axis in position {
		if value == item.entity.position[axis] {continue}
		offset := item.position_offset + 5 * axis
		bits: u32
		if edit.bytes[offset] == 2 &&
		   value >= -2147483648 &&
		   value <= 2147483647 &&
		   f64(i32(value)) == value {
			bits = u32(i32(value))
		} else {
			packed := f32(value)
			bits = transmute(u32)packed
			if bits & 0x7f80_0000 == 0x7f80_0000 || (value != 0 && packed == 0) {return .Malformed}
			edit.bytes[offset] = 1
		}
		for i in 0 ..< 4 {
			edit.bytes[offset + 1 + i] = u8(bits >> u32(8 * i))
		}
	}
	return .None
}
