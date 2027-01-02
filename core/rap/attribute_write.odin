// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:strings"

attribute_bytes :: proc(data: ^[dynamic]u8, a: ^Attribute_Record, value: string) -> bool {
	span := a.list.match
	field := a.list.data[a.list.index]
	kind := span.kind
	if field.path == "PositionInfo/angles[1]" {
		v, valid := mission.number(value)
		if !valid || !(abs(v) <= 3.4e38) {return false}
		if span.start == span.end {
			append(data, 2)
			add_bytes(data, "angles")
			append(data, 0, 3, 1, 0, 0, 0, 0, 1)
		} else if kind == 2 {
			// Array entries carry their own type byte. Promote integer headings to float.
			a.list.match.start -= 1
			append(data, 1)
		} else if kind != 1 {return false}
		at := reserve_word(data)
		put_word(data^[:], at, int(transmute(u32)f32(v)))
		if span.start == span.end {append(data, 1, 0, 0, 0, 0)}
		return true
	}
	if span.start == span.end {
		if field.numeric {kind = 2 if field.path == "Attributes/isPlayable" else 1}
		append(data, 1, kind)
		add_bytes(data, field.path[strings.last_index_byte(field.path, '/') + 1:])
		append(data, 0)
	}
	if !field.numeric {
		add_bytes(data, value)
		append(data, 0)
		return true
	}
	v, valid := mission.number(value)
	if !valid {return false}
	at := reserve_word(data)
	if kind == 2 {
		if v < -2147483648 || v > 2147483647 || f64(i32(v)) != v {return false}
		put_word(data^[:], at, int(u32(i32(v))))
	} else {
		if v != 0 && f32(v) == 0 {return false}
		put_word(data^[:], at, int(transmute(u32)f32(v)))
	}
	return true
}

// Recompute absolute pointers for both value growth and count varint growth.
// Existing entries retain their wire type and unrelated bytes.
patch_attribute :: proc(
	source: string,
	l: ^Layout,
	a: ^Attribute_Record,
	data: []u8,
) -> (
	string,
	bool,
) {
	count_bytes: [dynamic]u8
	defer delete(count_bytes)
	span := a.list.match
	if span.start == span.end {
		if a.count_at == 0 {return "", false}
		encode_count(&count_bytes, a.entries + 1)
	}
	count_delta := len(count_bytes) - (a.count_end - a.count_at)
	delta := len(data) - (span.end - span.start)
	size := len(source) + delta + count_delta
	if size > 64 << 20 {return "", false}
	out := make([]u8, size)
	at := copy(out, source[:a.count_at])
	at += copy(out[at:], count_bytes[:])
	at += copy(out[at:], source[a.count_end:span.start])
	at += copy(out[at:], data)
	copy(out[at:], source[span.end:])
	regions := Layout {
		count_end  = a.count_end,
		header_end = span.end,
	}
	g := Growth {
		count   = count_delta,
		headers = delta,
	}
	for ref in l.refs {
		put_word(out, shift(&regions, g, ref.location), shift(&regions, g, ref.target))
	}
	return string(out), true
}

set_attribute :: proc(source: string, id: int, path, value: string) -> (string, bool) {
	l: Layout
	defer release_layout(&l)
	a: Attribute_Record
	a.list.target = path
	defer mission.release_attributes(&a.list)
	if !collect_attributes(source, id, &l, &a) ||
	   !mission.validate_attribute(&a.list, value) {return "", false}
	data: [dynamic]u8
	defer delete(data)
	if !attribute_bytes(&data, &a, value) {return "", false}
	output, ok := patch_attribute(source, &l, &a, data[:])
	if !ok {return "", false}
	test: Layout
	defer release_layout(&test)
	check: Attribute_Record
	check.list.target = path
	defer mission.release_attributes(&check.list)
	if !collect_attributes(output, id, &test, &check) ||
	   !check.list.found {delete(output); return "", false}
	got := check.list.data[check.list.index]
	if got.numeric {
		x, _ := mission.number(value)
		y, _ := mission.number(got.value)
		if f32(x) != f32(y) {delete(output); return "", false}
	} else if got.value != value {delete(output); return "", false}
	return output, true
}
