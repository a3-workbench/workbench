// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:fmt"
import "core:strings"

@(private)
valid_prop :: proc(prop: Entity) -> bool {
	if !mission.valid_unit_side(prop) {return false}
	if (prop.kind != "Object" &&
		   !(prop.kind == "Trigger" && prop.object_type == "EmptyDetectorAreaR50")) ||
	   len(prop.object_type) == 0 ||
	   len(prop.object_type) > 255 {return false}
	for c, i in prop.object_type {
		if c == '_' || ('A' <= c && c <= 'Z') || ('a' <= c && c <= 'z') {continue}
		if i == 0 || c < '0' || c > '9' {return false}
	}
	for v in prop.position {
		f := f32(v)
		if transmute(u32)f & 0x7f800000 == 0x7f800000 || (v != 0 && f == 0) {return false}
	}
	return true
}

@(private)
put_word :: proc(dst: []u8, at, n: int) {
	for i in 0 ..< 4 {dst[at + i] = u8(n >> uint(i * 8))}
}

@(private)
reserve_word :: proc(dst: ^[dynamic]u8) -> int {
	at := len(dst^)
	append(dst, 0, 0, 0, 0)
	return at
}

@(private)
add_bytes :: proc(dst: ^[dynamic]u8, s: string) {
	append(dst, ..transmute([]u8)s)
}

@(private)
write_prop :: proc(dst: ^[dynamic]u8, base: int, prop: Entity) {
	if prop.kind == "Trigger" {write_trigger(dst, base, prop); return}
	// Group leaders also carry flags. All child pointers and ends are absolute.
	header := len(dst^)
	add_bytes(dst, "\x00\x06\x01\x00dataType\x00Object\x00\x00PositionInfo\x00")
	position_at := reserve_word(dst)
	side := mission.resolved_unit_side(prop)
	add_bytes(dst, "\x01\x00side\x00")
	add_bytes(dst, side if side != "" else "Empty")
	if side != "" {
		dst^[header + 1] = 7
		add_bytes(dst, "\x00\x01\x02flags\x00\x05\x00\x00")
	}
	add_bytes(dst, "\x00\x00Attributes\x00")
	attributes_at := reserve_word(dst)
	add_bytes(dst, "\x01\x02id\x00")
	id_at := reserve_word(dst)
	put_word(dst^[:], id_at, prop.id)
	add_bytes(dst, "\x01\x00type\x00")
	add_bytes(dst, prop.object_type)
	append(dst, 0)
	end_at := reserve_word(dst)
	put_word(dst^[:], position_at, base + len(dst^))
	add_bytes(dst, "\x00\x01\x02position\x00\x03")
	for v in prop.position {
		append(dst, 1)
		at := reserve_word(dst)
		put_word(dst^[:], at, int(transmute(u32)f32(v)))
	}
	pos_end := reserve_word(dst)
	put_word(dst^[:], pos_end, base + len(dst^))
	put_word(dst^[:], attributes_at, base + len(dst^))
	append(dst, 0, 0)
	attr_end := reserve_word(dst)
	put_word(dst^[:], attr_end, base + len(dst^))
	put_word(dst^[:], end_at, base + len(dst^))
}

Growth :: struct {
	count, headers, bodies: int,
}

@(private)
shift :: proc(l: ^Layout, g: Growth, at: int) -> int {
	result := at
	if at >= l.count_end {result += g.count}
	if at >= l.header_end {result += g.headers}
	if at >= l.body_end {result += g.bodies}
	return result
}

@(private)
relocate :: proc(l: ^Layout, g: Growth, output: []u8, items, next: int) {
	for ref in l.refs {
		dest := shift(l, g, ref.target)
		// A final descendant ends where new bodies begin. Ancestor ends and
		// the following sibling's start instead move past the new bodies.
		if ref.target == l.body_end && ref.location > l.header_end && ref.location < l.body_end {
			dest -= g.bodies
		}
		put_word(output, shift(l, g, ref.location), dest)
	}
	put_word(output, shift(l, g, l.items_at), items)
	put_word(output, shift(l, g, l.provider_at), next)
}

@(private)
append_records :: proc(source: string, l: ^Layout, props: []Entity, next: int) -> (string, Error) {
	total := l.items + len(props)
	encoded: [5]u8
	n := total + 1
	width := 0
	for n >= 128 {
		encoded[width] = u8(n & 127) | 128
		n >>= 7
		width += 1
	}
	encoded[width] = u8(n)
	width += 1
	headers, bodies: [dynamic]u8
	defer delete(headers)
	defer delete(bodies)
	offsets := make([]int, len(props))
	defer delete(offsets)
	for _, i in props {
		buf: [32]u8
		name := fmt.bprintf(buf[:], "Item%d", l.items + i)
		append(&headers, 0)
		add_bytes(&headers, name)
		append(&headers, 0)
		offsets[i] = reserve_word(&headers)
	}
	g := Growth {
		count   = width - (l.count_end - l.count_at),
		headers = len(headers),
	}
	group := next - mission.group_count(props)
	base := l.body_end + g.count + g.headers
	for prop, i in props {
		put_word(headers[:], offsets[i], base + len(bodies))
		if side := mission.resolved_unit_side(prop); side != "" {
			write_unit_group(&bodies, base, prop, side, group)
			group += 1
		} else {write_prop(&bodies, base, prop)}
	}
	g.bodies = len(bodies)
	size := len(source) + g.count + g.headers + g.bodies
	if size > 64 * 1024 * 1024 {return "", .Limit}
	output := make([]u8, size)
	at := copy(output, source[:l.count_at])
	at += copy(output[at:], encoded[:width])
	at += copy(output[at:], source[l.count_end:l.header_end])
	at += copy(output[at:], headers[:])
	at += copy(output[at:], source[l.header_end:l.body_end])
	at += copy(output[at:], bodies[:])
	copy(output[at:], source[l.body_end:])
	relocate(l, g, output, total, next)
	return string(output), .None
}

// Return an owned Eden binary mission copy. Do not write partial results.
append_props :: proc(source: string, props: []Entity) -> (string, Error) {
	if len(props) > 100_000 / 3 {return "", .Limit}
	l: Layout
	defer release_layout(&l)
	err := read_layout(source, &l)
	if err != .None {return "", err}
	if len(props) == 0 {return strings.clone(source), .None}
	next := l.next
	for prop in props {
		if !valid_prop(prop) || prop.id < l.next || prop.id >= MAX_ID || l.ids[prop.id] {
			return "", .Malformed
		}
		l.ids[prop.id] = true
		next = max(next, prop.id + 1)
	}
	next += mission.group_count(props)
	if next > MAX_ID {return "", .Limit}
	output, write_err := append_records(source, &l, props, next)
	if write_err != .None {return "", write_err}
	check: Layout
	defer release_layout(&check)
	verify := read_layout(output, &check)
	if verify != .None || check.items != l.items + len(props) || check.next != next {
		delete(output)
		if verify != .None {return "", verify}
		return "", .Malformed
	}
	return output, .None
}

// Eden stores trigger coordinates directly on the item. The only child is Attributes.
@(private)
write_trigger :: proc(dst: ^[dynamic]u8, base: int, prop: Entity) {
	add_bytes(dst, "\x00\x05\x01\x00dataType\x00Trigger\x00\x02position\x00\x03")
	for value in prop.position {
		append(dst, 1)
		at := reserve_word(dst)
		put_word(dst^[:], at, int(transmute(u32)f32(value)))
	}
	add_bytes(dst, "\x00Attributes\x00")
	attrs := reserve_word(dst)
	add_bytes(dst, "\x01\x02id\x00")
	id := reserve_word(dst)
	put_word(dst^[:], id, prop.id)
	add_bytes(dst, "\x01\x00type\x00EmptyDetectorAreaR50\x00")
	end := reserve_word(dst)
	put_word(dst^[:], attrs, base + len(dst^))
	append(dst, 0, 0)
	child_end := reserve_word(dst)
	put_word(dst^[:], child_end, base + len(dst^))
	put_word(dst^[:], end, base + len(dst^))
}
