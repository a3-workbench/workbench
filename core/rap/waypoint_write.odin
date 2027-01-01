// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:fmt"

write_control :: proc(dst: ^[dynamic]u8, key, value: string) {
	append(dst, 1, 0)
	add_bytes(dst, key)
	append(dst, 0)
	add_bytes(dst, value)
	append(dst, 0)
}

write_waypoint :: proc(dst: ^[dynamic]u8, base, id: int, change: mission.Route_Change) {
	append(dst, 0, 4)
	write_control(dst, "dataType", "Waypoint")
	add_bytes(dst, "\x02position\x00\x03")
	for v in change.position {
		append(dst, 1)
		at := reserve_word(dst)
		put_word(dst^[:], at, int(transmute(u32)f32(v)))
	}
	add_bytes(dst, "\x00Effects\x00")
	effects := reserve_word(dst)
	add_bytes(dst, "\x01\x02id\x00")
	id_at := reserve_word(dst)
	put_word(dst^[:], id_at, id)
	for value, i in change.values {
		if value == "" {continue}
		write_control(dst, mission.Waypoint_Keys[i], value)
		dst^[1] += 1
	}
	end := reserve_word(dst)
	put_word(dst^[:], effects, base + len(dst^))
	append(dst, 0, 0)
	child_end := reserve_word(dst)
	put_word(dst^[:], child_end, base + len(dst^))
	put_word(dst^[:], end, base + len(dst^))
}

append_waypoint :: proc(
	source: string,
	l: ^Layout,
	node: mission.Route_Node,
	change: mission.Route_Change,
) -> string {
	if l.next >= MAX_ID {return ""}
	l.count_at = node.header_start
	l.count_end = node.header_start + node.header_size
	l.header_end = node.close
	l.items_at = node.items.start
	l.body_end = node.body_end
	count_bytes, header, body_bytes: [dynamic]u8
	defer delete(count_bytes)
	defer delete(header)
	defer delete(body_bytes)
	encode_count(&count_bytes, node.entries + 1)
	append(&header, 0)
	add_bytes(&header, fmt.tprintf("Item%d", node.count))
	append(&header, 0)
	offset := reserve_word(&header)
	g := Growth {
		count   = len(count_bytes) - node.header_size,
		headers = len(header),
	}
	base := node.body_end + g.count + g.headers
	put_word(header[:], offset, base)
	write_waypoint(&body_bytes, base, l.next, change)
	g.bodies = len(body_bytes)
	size := len(source) + g.count + g.headers + g.bodies
	if size > 32 << 20 {return ""}
	out := make([]u8, size)
	at := copy(out, source[:l.count_at])
	at += copy(out[at:], count_bytes[:])
	at += copy(out[at:], source[l.count_end:l.header_end])
	at += copy(out[at:], header[:])
	at += copy(out[at:], source[l.header_end:l.body_end])
	at += copy(out[at:], body_bytes[:])
	copy(out[at:], source[l.body_end:])
	relocate(l, g, out, node.count + 1, l.next + 1)
	return string(out)
}

route_shift :: proc(edits: []mission.Route_Patch, offset: int) -> int {
	result := offset
	for e in edits {
		if offset >= e.end {result += len(e.replacement) - (e.end - e.start)}
	}
	return result
}

edit_waypoint :: proc(
	source: string,
	l: ^Layout,
	node: mission.Route_Node,
	change: mission.Route_Change,
) -> string {
	edits: [dynamic]mission.Route_Patch
	extra, count_bytes: [dynamic]u8
	defer delete(edits)
	defer delete(extra)
	defer delete(count_bytes)
	entries := node.entries
	for val, i in change.values {
		if val == node.values[i] {continue}
		t := node.fields[i]
		if t.start == 0 {
			write_control(&extra, mission.Waypoint_Keys[i], val)
			entries += 1
		} else {append(&edits, mission.Route_Patch{t.start, t.start + len(t.text), val})}
	}
	if len(extra) > 0 {
		append(&edits, mission.Route_Patch{node.close, node.close, string(extra[:])})
		encode_count(&count_bytes, entries)
		append(
			&edits,
			mission.Route_Patch {
				node.header_start,
				node.header_start + node.header_size,
				string(count_bytes[:]),
			},
		)
	}
	out := mission.patch_routes(source, edits[:])
	if out == "" {return ""}
	bytes := transmute([]u8)out
	for ref in l.refs {put_word(bytes, route_shift(edits[:], ref.location), route_shift(edits[:], ref.target))}
	return out
}

with_waypoint :: proc(source: string, change: mission.Route_Change) -> (string, bool) {
	l: Layout
	defer release_layout(&l)
	nodes, ok := binary_routes(source, &l)
	defer delete(nodes)
	if !ok {return "", false}
	target, valid := mission.route_target(nodes[:], change)
	if !valid {return "", false}
	result: string
	if change.id <
	   0 {result = append_waypoint(source, &l, target, change)} else {result = edit_waypoint(source, &l, target, change)}
	return result, result != ""
}
